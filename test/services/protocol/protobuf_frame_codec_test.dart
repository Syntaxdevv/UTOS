import 'package:flutter_test/flutter_test.dart';
import 'package:utos/services/protocol/protobuf_frame_codec.dart';

void main() {
  group('ProtobufFrameCodec', () {
    test('encodes a message with a varint length prefix', () {
      final message = [0x08, 0x01];

      final encoded = ProtobufFrameCodec.encodeFrame(message);

      expect(encoded, orderedEquals([0x02, 0x08, 0x01]));
    });

    test('encodes a message longer than 127 bytes', () {
      final message = List<int>.filled(130, 0x01);

      final encoded = ProtobufFrameCodec.encodeFrame(message);

      expect(encoded[0], 0x82);
      expect(encoded[1], 0x01);
      expect(encoded.length, 132);
    });

    test('encodes an empty message', () {
      final encoded = ProtobufFrameCodec.encodeFrame([]);

      expect(encoded, orderedEquals([0x00]));
    });

    test('accepts a message at the maximum size', () {
      final message = List<int>.filled(ProtobufFrameCodec.maxMessageSize, 0x01);

      final encoded = ProtobufFrameCodec.encodeFrame(message);

      expect(encoded.length, ProtobufFrameCodec.maxMessageSize + 3);
    });

    test('rejects messages exceeding the maximum size', () {
      final message = List<int>.filled(
        ProtobufFrameCodec.maxMessageSize + 1,
        0x01,
      );

      expect(
        () => ProtobufFrameCodec.encodeFrame(message),
        throwsFormatException,
      );
    });
  });

  group('ProtobufFrameDecoder', () {
    test('decodes a complete message', () {
      final decoder = ProtobufFrameDecoder();

      final messages = decoder.addChunk([0x02, 0x08, 0x01]);

      expect(messages, hasLength(1));
      expect(messages.first, orderedEquals([0x08, 0x01]));
    });

    test('waits for the remaining bytes of an incomplete message', () {
      final decoder = ProtobufFrameDecoder();

      final firstChunk = decoder.addChunk([0x03, 0x08]);
      final secondChunk = decoder.addChunk([0x01]);
      final thirdChunk = decoder.addChunk([0x10]);

      expect(firstChunk, isEmpty);
      expect(secondChunk, isEmpty);
      expect(thirdChunk, hasLength(1));

      expect(thirdChunk.first, orderedEquals([0x08, 0x01, 0x10]));
    });

    test('decodes multiple messages in one chunk', () {
      final decoder = ProtobufFrameDecoder();

      final messages = decoder.addChunk([0x02, 0x08, 0x01, 0x02, 0x10, 0x02]);

      expect(messages, hasLength(2));
      expect(messages[0], orderedEquals([0x08, 0x01]));
      expect(messages[1], orderedEquals([0x10, 0x02]));
    });

    test('handles a multi-byte length prefix', () {
      final decoder = ProtobufFrameDecoder();

      final payload = List<int>.filled(130, 0x01);

      final frame = [0x82, 0x01, ...payload];

      final messages = decoder.addChunk(frame);

      expect(messages, hasLength(1));
      expect(messages.first, orderedEquals(payload));
    });

    test('handles a length prefix split across chunks', () {
      final decoder = ProtobufFrameDecoder();

      final firstChunk = decoder.addChunk([0x82]);
      final secondChunk = decoder.addChunk([0x01]);

      final payload = List<int>.filled(130, 0x01);

      final thirdChunk = decoder.addChunk(payload);

      expect(firstChunk, isEmpty);
      expect(secondChunk, isEmpty);
      expect(thirdChunk, hasLength(1));
      expect(thirdChunk.first, orderedEquals(payload));
    });

    test('rejects an invalid fifth varint byte', () {
      final decoder = ProtobufFrameDecoder();

      expect(
        () => decoder.addChunk([0x80, 0x80, 0x80, 0x80, 0x10]),
        throwsFormatException,
      );
    });

    test('rejects a varint with five continuation bytes', () {
      final decoder = ProtobufFrameDecoder();

      expect(
        () => decoder.addChunk([0x80, 0x80, 0x80, 0x80, 0x80]),
        throwsFormatException,
      );
    });

    test('rejects an oversized incoming message', () {
      final decoder = ProtobufFrameDecoder();

      expect(() => decoder.addChunk([0x81, 0x80, 0x40]), throwsFormatException);
    });

    test('accepts an incoming message at maximum size', () {
      final decoder = ProtobufFrameDecoder();

      final payload = List<int>.filled(
        ProtobufFrameDecoder.maxMessageSize,
        0x01,
      );

      final frame = ProtobufFrameCodec.encodeFrame(payload);

      final messages = decoder.addChunk(frame);

      expect(messages, hasLength(1));
      expect(messages.first.length, payload.length);
    });

    test('handles an empty message', () {
      final decoder = ProtobufFrameDecoder();

      final messages = decoder.addChunk([0x00]);

      expect(messages, hasLength(1));
      expect(messages.first, isEmpty);
    });

    test('decodes a valid message followed by an incomplete frame', () {
      final decoder = ProtobufFrameDecoder();

      final messages = decoder.addChunk([0x02, 0x08, 0x01, 0x03, 0x10]);

      expect(messages, hasLength(1));
      expect(messages.first, orderedEquals([0x08, 0x01]));

      final remaining = decoder.addChunk([0x02, 0x18]);

      expect(remaining, hasLength(1));
      expect(remaining.first, orderedEquals([0x10, 0x02, 0x18]));
    });

    test('ignores an empty incoming chunk', () {
      final decoder = ProtobufFrameDecoder();

      final messages = decoder.addChunk([]);

      expect(messages, isEmpty);
    });

    test('reset clears incomplete buffered data', () {
      final decoder = ProtobufFrameDecoder();

      decoder.addChunk([0x03, 0x08]);

      decoder.reset();

      final messages = decoder.addChunk([0x10]);

      expect(messages, isEmpty);
    });

    test('can decode a valid frame after reset', () {
      final decoder = ProtobufFrameDecoder();

      decoder.addChunk([0x03, 0x08]);

      decoder.reset();

      final messages = decoder.addChunk([0x02, 0x10, 0x02]);

      expect(messages, hasLength(1));
      expect(messages.first, orderedEquals([0x10, 0x02]));
    });
  });
}
