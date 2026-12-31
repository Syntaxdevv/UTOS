import 'dart:typed_data';

class ProtobufFrameCodec {
  static const int maxMessageSize = 1024 * 1024;
  static const int maxLengthPrefixSize = 5;

  /// Adds a varint length prefix to a serialized protobuf message.
  static Uint8List encodeFrame(List<int> messageBytes) {
    if (messageBytes.length > maxMessageSize) {
      throw const FormatException('Protobuf message is too large.');
    }

    final builder = BytesBuilder(copy: false);
    var length = messageBytes.length;

    while (length >= 0x80) {
      builder.addByte((length & 0x7F) | 0x80);
      length >>= 7;
    }

    builder.addByte(length);
    builder.add(messageBytes);

    return builder.takeBytes();
  }
}

class ProtobufFrameDecoder {
  static const int maxMessageSize = ProtobufFrameCodec.maxMessageSize;

  static const int maxLengthPrefixSize = ProtobufFrameCodec.maxLengthPrefixSize;

  /// Maximum incomplete frame data retained by the decoder.
  static const int maxBufferedSize = maxMessageSize + maxLengthPrefixSize;

  final List<int> _buffer = [];

  /// Receives TCP chunks and returns all complete protobuf messages.
  ///
  /// Supports:
  /// - Fragmented messages.
  /// - Multiple messages in one chunk.
  /// - Multi-byte varint length prefixes.
  /// - Empty protobuf messages.
  ///
  /// Throws [FormatException] when a frame is invalid or oversized.
  List<Uint8List> addChunk(List<int> chunk) {
    if (chunk.isEmpty) {
      return [];
    }

    _buffer.addAll(chunk);

    final messages = <Uint8List>[];

    while (_buffer.isNotEmpty) {
      final header = _tryReadLength();

      if (header == null) {
        break;
      }

      final (messageLength, prefixLength) = header;

      if (messageLength > maxMessageSize) {
        throw const FormatException('Protobuf message is too large.');
      }

      final frameEnd = prefixLength + messageLength;

      if (_buffer.length < frameEnd) {
        break;
      }

      messages.add(Uint8List.fromList(_buffer.sublist(prefixLength, frameEnd)));

      _buffer.removeRange(0, frameEnd);
    }

    // A valid incomplete frame cannot exceed the maximum
    // message size plus its maximum length prefix.
    if (_buffer.length > maxBufferedSize) {
      throw const FormatException(
        'Protobuf receive buffer exceeded the maximum size.',
      );
    }

    return messages;
  }

  /// Attempts to decode a 32-bit unsigned varint length prefix.
  ///
  /// Returns null when the prefix is incomplete.
  /// Throws [FormatException] when the prefix is invalid.
  (int, int)? _tryReadLength() {
    var result = 0;

    for (var i = 0; i < maxLengthPrefixSize; i++) {
      if (i >= _buffer.length) {
        return null;
      }

      final byte = _buffer[i];

      if (byte < 0 || byte > 0xFF) {
        throw const FormatException('Invalid protobuf length prefix.');
      }

      // A 32-bit varint can only use the lowest
      // four bits of its fifth byte.
      if (i == 4 && (byte & 0xF0) != 0) {
        throw const FormatException('Invalid protobuf length prefix.');
      }

      result |= (byte & 0x7F) << (7 * i);

      if ((byte & 0x80) == 0) {
        return (result, i + 1);
      }
    }

    throw const FormatException('Invalid protobuf length prefix.');
  }

  /// Clears any incomplete buffered data.
  void reset() {
    _buffer.clear();
  }
}
