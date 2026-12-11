import 'package:phone_numbers_parser/phone_numbers_parser.dart';

class Country {
  final IsoCode iso;
  final String name;
  final String flag;
  const Country(this.iso, this.name, this.flag);

  String get dialCode => '+${PhoneNumber.parse('', destinationCountry: iso).countryCode}';
}

/// Countries offered in the phone-number picker (Pakistan first).
const countries = <Country>[
  Country(IsoCode.PK, 'Pakistan', '🇵🇰'),
  Country(IsoCode.AE, 'United Arab Emirates', '🇦🇪'),
  Country(IsoCode.SA, 'Saudi Arabia', '🇸🇦'),
  Country(IsoCode.GB, 'United Kingdom', '🇬🇧'),
  Country(IsoCode.US, 'United States', '🇺🇸'),
  Country(IsoCode.CA, 'Canada', '🇨🇦'),
  Country(IsoCode.IN, 'India', '🇮🇳'),
  Country(IsoCode.AF, 'Afghanistan', '🇦🇫'),
  Country(IsoCode.BD, 'Bangladesh', '🇧🇩'),
  Country(IsoCode.CN, 'China', '🇨🇳'),
  Country(IsoCode.QA, 'Qatar', '🇶🇦'),
  Country(IsoCode.KW, 'Kuwait', '🇰🇼'),
  Country(IsoCode.OM, 'Oman', '🇴🇲'),
  Country(IsoCode.BH, 'Bahrain', '🇧🇭'),
  Country(IsoCode.IR, 'Iran', '🇮🇷'),
  Country(IsoCode.TR, 'Turkey', '🇹🇷'),
  Country(IsoCode.RU, 'Russia', '🇷🇺'),
  Country(IsoCode.DE, 'Germany', '🇩🇪'),
  Country(IsoCode.FR, 'France', '🇫🇷'),
  Country(IsoCode.IT, 'Italy', '🇮🇹'),
  Country(IsoCode.ES, 'Spain', '🇪🇸'),
  Country(IsoCode.NL, 'Netherlands', '🇳🇱'),
  Country(IsoCode.SE, 'Sweden', '🇸🇪'),
  Country(IsoCode.NO, 'Norway', '🇳🇴'),
  Country(IsoCode.AU, 'Australia', '🇦🇺'),
  Country(IsoCode.NZ, 'New Zealand', '🇳🇿'),
  Country(IsoCode.MY, 'Malaysia', '🇲🇾'),
  Country(IsoCode.ID, 'Indonesia', '🇮🇩'),
  Country(IsoCode.JP, 'Japan', '🇯🇵'),
  Country(IsoCode.KR, 'South Korea', '🇰🇷'),
  Country(IsoCode.EG, 'Egypt', '🇪🇬'),
  Country(IsoCode.NG, 'Nigeria', '🇳🇬'),
  Country(IsoCode.KE, 'Kenya', '🇰🇪'),
  Country(IsoCode.ZA, 'South Africa', '🇿🇦'),
  Country(IsoCode.BR, 'Brazil', '🇧🇷'),
  Country(IsoCode.MX, 'Mexico', '🇲🇽'),
  Country(IsoCode.UA, 'Ukraine', '🇺🇦'),
  Country(IsoCode.PL, 'Poland', '🇵🇱'),
];

class PhoneCheck {
  final bool valid;
  final String? e164;
  final String? error;
  const PhoneCheck.ok(this.e164)
      : valid = true,
        error = null;
  const PhoneCheck.bad(this.error)
      : valid = false,
        e164 = null;
}

/// Validates a phone number for [country] using libphonenumber metadata.
PhoneCheck checkPhone(String input, Country country) {
  final digits = input.replaceAll(RegExp(r'[^0-9+]'), '');
  if (digits.isEmpty) return const PhoneCheck.bad('Enter your phone number');
  try {
    final number = digits.startsWith('+')
        ? PhoneNumber.parse(digits)
        : PhoneNumber.parse(digits, destinationCountry: country.iso);
    if (!number.isValid()) {
      return PhoneCheck.bad('This is not a valid ${country.name} phone number');
    }
    if (!number.isValid(type: PhoneNumberType.mobile) &&
        !number.isValid(type: PhoneNumberType.fixedLine)) {
      return const PhoneCheck.bad('Please use a mobile number that has WhatsApp');
    }
    return PhoneCheck.ok(number.international.replaceAll(' ', ''));
  } catch (_) {
    return PhoneCheck.bad('This is not a valid ${country.name} phone number');
  }
}

/// "+923001234567" -> "+92 300 1234567"
String prettyPhone(String e164) {
  try {
    final n = PhoneNumber.parse(e164);
    return '+${n.countryCode} ${n.formatNsn()}';
  } catch (_) {
    return e164;
  }
}
