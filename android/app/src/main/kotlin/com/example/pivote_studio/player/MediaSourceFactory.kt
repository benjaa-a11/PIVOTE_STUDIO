package com.example.pivote_studio.player

import android.content.Context
import android.net.Uri
import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.ParserException
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.HttpDataSource
import androidx.media3.exoplayer.dash.DashMediaSource
import androidx.media3.exoplayer.dash.DefaultDashChunkSource
import androidx.media3.exoplayer.drm.DrmSessionManager
import androidx.media3.exoplayer.drm.DrmSessionManagerProvider
import androidx.media3.exoplayer.hls.DefaultHlsExtractorFactory
import androidx.media3.exoplayer.hls.HlsMediaSource
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import androidx.media3.exoplayer.upstream.DefaultLoadErrorHandlingPolicy
import androidx.media3.exoplayer.upstream.LoadErrorHandlingPolicy
import androidx.media3.extractor.DefaultExtractorsFactory
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.ExtractorsFactory
import androidx.media3.extractor.flv.FlvExtractor
import androidx.media3.extractor.ts.DefaultTsPayloadReaderFactory
import androidx.media3.extractor.ts.TsExtractor
import com.example.pivote_studio.data.StreamChannel
import com.example.pivote_studio.data.StreamFormat
import com.example.pivote_studio.drm.PivoteDrmManager
import com.example.pivote_studio.network.StreamHttpDataSourceFactory

/**
 * Fábrica de MediaSources unificada y optimizada para TV en vivo (Media3 ExoPlayer).
 *
 * Soporta:
 *   • DASH (.mpd)       → DashMediaSource (live con SegmentTimeline/UTCTiming, multi-periodo, CENC y CBCS)
 *   • HLS (.m3u8)       → HlsMediaSource (playlists rotativas, #EXT-X-DISCONTINUITY, TS/fMP4, AES-128, SAMPLE-AES)
 *   • Progresivo / TS   → ProgressiveMediaSource (MPEG-TS continuo directo con MODE_MULTI_PMT, MP4, MKV, AAC)
 */
@OptIn(UnstableApi::class)
object StreamMediaSourceFactory {

    private const val SUBTAG = "MediaSource"

    /**
     * Orden de fallback cuando el formato no puede inferirse por extensión ni MIME:
     *   • Con DRM: probar DASH → HLS → progresivo/TS.
     *   • Sin DRM (proxies/IPTV sin extensión): probar HLS → progresivo/TS → DASH.
     */
    val PROBE_ORDER = listOf(StreamFormat.DASH, StreamFormat.HLS, StreamFormat.PROGRESSIVE)
    val NON_DRM_PROBE_ORDER = listOf(StreamFormat.HLS, StreamFormat.PROGRESSIVE, StreamFormat.DASH)

    /**
     * Política inteligente de reintentos para Live TV, proxies HLS/Xtream y HTTP-FLV en vivo:
     *   • 401/403/410/451 y errores de parseo fallan rápido para que NativeMediaPlayer rote
     *     cabeceras o renueve el token sin perder segundos reintentando el mismo rechazo.
     *   • 404 en segmentos HLS en vivo (rotación de segmento en origen Xtream) y errores
     *     transitorios 502/503/504/429/408/timeout/socket en HLS o FLV reintentan con backoff corto.
     */
    private class LiveStreamLoadErrorHandlingPolicy(
        private val isHls: Boolean,
        private val isFlv: Boolean,
        private val minRetries: Int
    ) : DefaultLoadErrorHandlingPolicy(minRetries) {

        private val liveRetries: Int
            get() = when {
                isHls -> NativePlayerConfig.HLS_LOAD_ERROR_MIN_RETRIES
                isFlv -> NativePlayerConfig.FLV_LOAD_ERROR_MIN_RETRIES
                else -> minRetries
            }

        override fun getRetryDelayMsFor(
            loadErrorInfo: LoadErrorHandlingPolicy.LoadErrorInfo
        ): Long {
            val exception = loadErrorInfo.exception
            val dataType = loadErrorInfo.mediaLoadData.dataType

            if (exception is ParserException) {
                return C.TIME_UNSET
            }

            if (exception is HttpDataSource.InvalidResponseCodeException) {
                val status = exception.responseCode
                return when {
                    status == 401 || status == 403 || status == 410 || status == 451 ->
                        C.TIME_UNSET

                    status == 404 && dataType == C.DATA_TYPE_MANIFEST ->
                        if (loadErrorInfo.errorCount <= 1) 400L else C.TIME_UNSET

                    isHls && status == 404 && dataType == C.DATA_TYPE_MEDIA ->
                        if (loadErrorInfo.errorCount <= 3) 400L * loadErrorInfo.errorCount else C.TIME_UNSET

                    status == 408 || status == 429 || status in 500..599 -> {
                        if (loadErrorInfo.errorCount <= liveRetries) {
                            (450L shl (loadErrorInfo.errorCount - 1).coerceAtMost(3)).coerceAtMost(3_000L)
                        } else {
                            C.TIME_UNSET
                        }
                    }

                    else -> super.getRetryDelayMsFor(loadErrorInfo)
                }
            }

            if ((isHls || isFlv) && loadErrorInfo.errorCount <= liveRetries) {
                return (450L shl (loadErrorInfo.errorCount - 1).coerceAtMost(3)).coerceAtMost(3_000L)
            }

            return super.getRetryDelayMsFor(loadErrorInfo)
        }

        override fun getMinimumLoadableRetryCount(dataType: Int): Int {
            return if ((isHls || isFlv) && dataType == C.DATA_TYPE_MEDIA) {
                liveRetries
            } else {
                minRetries
            }
        }
    }

    fun createMediaSource(
        context: Context,
        channel: StreamChannel,
        format: StreamFormat,
        forceL3: Boolean = channel.forceWidevineL3,
        allowChunklessHls: Boolean = true,
        useProxy: Boolean = false
    ): MediaSource {
        require(channel.originalUrl.isNotBlank()) { "URL del canal no puede estar vacía" }

        val targetUrl = if (useProxy) {
            NativePlayerConfig.wrapWithProxy(
                rawUrl = channel.originalUrl.trim(),
                proxyTemplateOrBase = channel.proxyUrl,
                referer = channel.headers["Referer"]
            )
        } else {
            channel.originalUrl.trim()
        }

        val uri = Uri.parse(targetUrl)
        require(uri.scheme != null) { "URL inválida: falta el esquema (http/https)" }

        val dataSourceFactory = StreamHttpDataSourceFactory.create(context, channel.headers, targetUrl)

        val licenseFactory = StreamHttpDataSourceFactory.createHttp(
            channel.headers + channel.licenseHeaders,
            channel.licenseUrl ?: targetUrl
        )
        val drmManager: DrmSessionManager? =
            PivoteDrmManager.buildDrmSessionManager(channel, licenseFactory, forceL3)
        val drmProvider: DrmSessionManagerProvider? =
            drmManager?.let { manager -> DrmSessionManagerProvider { manager } }

        val errorPolicy = LiveStreamLoadErrorHandlingPolicy(
            isHls = (format == StreamFormat.HLS),
            isFlv = (format == StreamFormat.FLV),
            minRetries = NativePlayerConfig.LOAD_ERROR_MIN_RETRIES
        )

        NativePlayerConfig.logI(
            SUBTAG,
            "MediaSource → format=$format drm=${channel.drmScheme}(${channel.encryptionScheme}) " +
                "l3=$forceL3 chunkless=$allowChunklessHls proxy=$useProxy " +
                "url=${PlayerErrorMapper.sanitizeUrl(targetUrl)}"
        )

        // Para HLS NO se fuerza un offset objetivo: con segmentos de 6-10 s un target de 3.5 s
        // queda por debajo de la distancia mínima segura al borde y provoca rebuffering/saltos
        // constantes. Se respeta el HOLD-BACK/PART-HOLD-BACK del propio playlist.
        val liveConfig = MediaItem.LiveConfiguration.Builder()
            .apply {
                if (format == StreamFormat.DASH) {
                    setTargetOffsetMs(NativePlayerConfig.LIVE_TARGET_OFFSET_MS)
                    setMinOffsetMs(NativePlayerConfig.LIVE_MIN_OFFSET_MS)
                    setMaxOffsetMs(NativePlayerConfig.LIVE_MAX_OFFSET_MS)
                }
            }
            .setMinPlaybackSpeed(NativePlayerConfig.LIVE_MIN_SPEED)
            .setMaxPlaybackSpeed(NativePlayerConfig.LIVE_MAX_SPEED)
            .build()

        val mediaItemBuilder = MediaItem.Builder()
            .setUri(uri)
            .setMediaId(targetUrl)
            .setLiveConfiguration(liveConfig)
            .apply {
                when (format) {
                    StreamFormat.DASH -> setMimeType(MimeTypes.APPLICATION_MPD)
                    StreamFormat.HLS -> setMimeType(MimeTypes.APPLICATION_M3U8)
                    StreamFormat.FLV -> setMimeType(MimeTypes.VIDEO_FLV)
                    else -> Unit
                }
            }

        val mediaItem = mediaItemBuilder.build()

        // NOTA CRÍTICA PARA M3U8 y MPEG-TS EN VIVO:
        //   1. No activar FLAG_DETECT_ACCESS_UNITS porque muchos encoders IPTV omiten delimitadores
        //      AUD NAL y dejan a H264Reader esperando indefinidamente el primer frame ("solo audio").
        //   2. FLAG_ALLOW_NON_IDR_KEYFRAMES permite arrancar video rápido en streams cuyos keyframes
        //      usan recovery points en vez de IDR estrictos.
        //   3. FLAG_IGNORE_SPLICE_INFO_STREAM evita fallos de parseo ante marcadores SCTE-35 de publicidad.
        val tsPayloadFlags = DefaultTsPayloadReaderFactory.FLAG_ALLOW_NON_IDR_KEYFRAMES or
            DefaultTsPayloadReaderFactory.FLAG_IGNORE_SPLICE_INFO_STREAM

        return when (format) {
            StreamFormat.DASH -> DashMediaSource.Factory(
                DefaultDashChunkSource.Factory(dataSourceFactory),
                dataSourceFactory
            )
                .setFallbackTargetLiveOffsetMs(NativePlayerConfig.LIVE_TARGET_OFFSET_MS)
                .setLoadErrorHandlingPolicy(errorPolicy)
                .apply { drmProvider?.let { setDrmSessionManagerProvider(it) } }
                .createMediaSource(mediaItem)

            StreamFormat.HLS -> HlsMediaSource.Factory(dataSourceFactory)
                .setExtractorFactory(
                    DefaultHlsExtractorFactory(
                        tsPayloadFlags,
                        /* exposeCea608WhenMissingDeclarations = */ false
                    )
                )
                .setAllowChunklessPreparation(allowChunklessHls)
                .setTimestampAdjusterInitializationTimeoutMs(12_000L)
                .setLoadErrorHandlingPolicy(errorPolicy)
                .apply { drmProvider?.let { setDrmSessionManagerProvider(it) } }
                .createMediaSource(mediaItem)

            StreamFormat.FLV -> {
                // Extractor FLV dedicado: arranca directo en los primeros 9 bytes ("FLV\x01")
                // sin sondear extractores ajenos. Si el servidor entrega TS/MP4/HLS bajo .flv,
                // NativeMediaPlayer hace fallback automático a PROGRESSIVE → HLS.
                val flvExtractors = object : ExtractorsFactory {
                    override fun createExtractors(): Array<Extractor> = arrayOf(FlvExtractor())
                }
                ProgressiveMediaSource.Factory(dataSourceFactory, flvExtractors)
                    .setLoadErrorHandlingPolicy(errorPolicy)
                    .setContinueLoadingCheckIntervalBytes(
                        NativePlayerConfig.FLV_CONTINUE_LOADING_CHECK_INTERVAL_BYTES
                    )
                    .apply { drmProvider?.let { setDrmSessionManagerProvider(it) } }
                    .createMediaSource(mediaItem)
            }

            StreamFormat.PROGRESSIVE, StreamFormat.SMOOTH, StreamFormat.UNKNOWN -> {
                val extractors = DefaultExtractorsFactory()
                    .setConstantBitrateSeekingEnabled(true)
                    .setConstantBitrateSeekingAlwaysEnabled(true)
                    .setTsExtractorMode(TsExtractor.MODE_MULTI_PMT)
                    .setTsExtractorFlags(tsPayloadFlags)

                ProgressiveMediaSource.Factory(dataSourceFactory, extractors)
                    .setLoadErrorHandlingPolicy(errorPolicy)
                    .setContinueLoadingCheckIntervalBytes(256 * 1024)
                    .apply { drmProvider?.let { setDrmSessionManagerProvider(it) } }
                    .createMediaSource(mediaItem)
            }
        }
    }
}
