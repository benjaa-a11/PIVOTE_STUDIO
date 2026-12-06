import 'package:pivote/features/preferences/data/models/soccer_preferences.dart';

/// Catálogo estático de países (nombres en español) con bandera emoji.
class CountryCatalog {
  CountryCatalog._();

  static String _flag(String code) {
    switch (code) {
      case 'ENG':
        return '\u{1F3F4}\u{E0067}\u{E0062}\u{E0065}\u{E006E}\u{E0067}\u{E007F}';
      case 'SCT':
        return '\u{1F3F4}\u{E0067}\u{E0062}\u{E0073}\u{E0063}\u{E0074}\u{E007F}';
      case 'WLS':
        return '\u{1F3F4}\u{E0067}\u{E0062}\u{E0077}\u{E006C}\u{E0073}\u{E007F}';
    }
    if (code.length != 2) return '🏳️';
    return String.fromCharCodes(
      code.toUpperCase().codeUnits.map((c) => 0x1F1E6 + c - 65),
    );
  }

  static PrefCountry _c(String code, String name, [List<String> aliases = const []]) {
    return PrefCountry(
      code: code,
      name: name,
      flag: _flag(code),
      aliases: aliases,
    );
  }

  static final List<PrefCountry> all = List.unmodifiable([
    _c('AR', 'Argentina'),
    _c('BR', 'Brasil', ['Brazil']),
    _c('UY', 'Uruguay'),
    _c('CL', 'Chile'),
    _c('PY', 'Paraguay'),
    _c('BO', 'Bolivia'),
    _c('PE', 'Perú', ['Peru']),
    _c('CO', 'Colombia'),
    _c('EC', 'Ecuador'),
    _c('VE', 'Venezuela'),
    _c('MX', 'México', ['Mexico']),
    _c('US', 'Estados Unidos', ['USA', 'EEUU', 'EE.UU.']),
    _c('CA', 'Canadá', ['Canada']),
    _c('CR', 'Costa Rica'),
    _c('PA', 'Panamá', ['Panama']),
    _c('HN', 'Honduras'),
    _c('GT', 'Guatemala'),
    _c('SV', 'El Salvador'),
    _c('CU', 'Cuba'),
    _c('DO', 'República Dominicana'),
    _c('JM', 'Jamaica'),
    _c('ES', 'España', ['Spain']),
    _c('PT', 'Portugal'),
    _c('FR', 'Francia', ['France']),
    _c('IT', 'Italia', ['Italy']),
    _c('DE', 'Alemania', ['Germany']),
    _c('ENG', 'Inglaterra', ['England']),
    _c('SCT', 'Escocia', ['Scotland']),
    _c('WLS', 'Gales', ['Wales']),
    _c('IE', 'Irlanda', ['Ireland']),
    _c('NL', 'Países Bajos', ['Holanda', 'Netherlands']),
    _c('BE', 'Bélgica', ['Belgica', 'Belgium']),
    _c('CH', 'Suiza', ['Switzerland']),
    _c('AT', 'Austria'),
    _c('HR', 'Croacia', ['Croatia']),
    _c('RS', 'Serbia'),
    _c('PL', 'Polonia', ['Poland']),
    _c('CZ', 'República Checa', ['Chequia', 'Czech Republic']),
    _c('DK', 'Dinamarca', ['Denmark']),
    _c('SE', 'Suecia', ['Sweden']),
    _c('NO', 'Noruega', ['Norway']),
    _c('FI', 'Finlandia', ['Finland']),
    _c('GR', 'Grecia', ['Greece']),
    _c('TR', 'Turquía', ['Turquia', 'Turkey']),
    _c('UA', 'Ucrania', ['Ukraine']),
    _c('RU', 'Rusia', ['Russia']),
    _c('RO', 'Rumania', ['Romania']),
    _c('HU', 'Hungría', ['Hungria', 'Hungary']),
    _c('MA', 'Marruecos', ['Morocco']),
    _c('SN', 'Senegal'),
    _c('NG', 'Nigeria'),
    _c('GH', 'Ghana'),
    _c('CM', 'Camerún', ['Camerun', 'Cameroon']),
    _c('EG', 'Egipto', ['Egypt']),
    _c('DZ', 'Argelia', ['Algeria']),
    _c('TN', 'Túnez', ['Tunez', 'Tunisia']),
    _c('CI', 'Costa de Marfil', ['Ivory Coast']),
    _c('ZA', 'Sudáfrica', ['Sudafrica', 'South Africa']),
    _c('JP', 'Japón', ['Japon', 'Japan']),
    _c('KR', 'Corea del Sur', ['South Korea', 'Korea Republic']),
    _c('CN', 'China'),
    _c('AU', 'Australia'),
    _c('SA', 'Arabia Saudita', ['Arabia Saudí', 'Saudi Arabia']),
    _c('IR', 'Irán', ['Iran']),
    _c('QA', 'Catar', ['Qatar']),
    _c('AE', 'Emiratos Árabes Unidos', ['Emiratos Arabes']),
  ]);
}
