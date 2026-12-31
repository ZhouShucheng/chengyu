import 'text_decoding_common.dart';

Future<DecodedText> decodeTextBytes(
  List<int> bytes, {
  String encoding = 'auto',
}) async => decodeTextPure(bytes, encoding: encoding);
