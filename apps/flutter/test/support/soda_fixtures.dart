import 'dart:io';

String loadSodaFixture(String name) =>
    File('test/fixtures/music_feed/soda/$name').readAsStringSync();
