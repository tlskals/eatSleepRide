import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('안드로이드: 비발디 영상 서버의 빠진 중간 인증서를 앱이 보충한다', () {
    const res = 'android/app/src/main/res';
    final config = File('$res/xml/network_security_config.xml').readAsStringSync();
    expect(config, contains('skirds.daemyung.com'));
    expect(config, contains('@raw/thawte_tls_rsa_ca_g1'));
    expect(File('$res/raw/thawte_tls_rsa_ca_g1.pem').readAsStringSync(), contains('BEGIN CERTIFICATE'));
  });
}
