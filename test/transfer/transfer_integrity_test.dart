import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:simpleshare/core/transfer/transfer_integrity.dart';

void main() {
  group('TransferIntegrity & StreamingSha256Sink', () {
    test(
      'computes identical SHA-256 incrementally across multiple chunks',
      () async {
        final chunks = <List<int>>[
          utf8.encode('SimpleShare '),
          utf8.encode('streaming '),
          utf8.encode('SHA-256 check!'),
        ];

        final sink = StreamingSha256Sink();
        for (final chunk in chunks) {
          sink.add(chunk);
        }
        final sinkDigest = sink.close();
        final streamDigest = await TransferIntegrity.computeSha256(
          Stream<List<int>>.fromIterable(chunks),
        );

        expect(sinkDigest, equals(streamDigest));
        expect(sinkDigest, hasLength(64));
      },
    );
  });
}
