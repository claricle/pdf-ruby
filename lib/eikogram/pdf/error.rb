# frozen_string_literal: true

module Eikogram
  module Pdf
    # Base class for every Eikogram::Pdf error. Rescue this to catch anything the
    # gem raises. Subclasses carry typed metadata about the failure.
    class Error < StandardError; end

    # Lexing or parsing the byte stream failed. Carries +source_position+
    # (a [line, column] pair or byte offset) when known. Object-stream
    # errors use a Hash with "object", "object_stream", and "body_offset"
    # (relative to the decoded body, excluding the object-stream header).
    class ParseError < Error
      # A parser exceeded the configured limit for nested containers.
      class NestingDepthExceeded < ParseError; end

      attr_reader :source_position

      def initialize(message, source_position: nil)
        @source_position = source_position
        super(message)
      end
    end

    # Lexer hit a byte or construct it could not consume (bad hex digit,
    # unterminated string literal, invalid number, etc.).
    class LexError < ParseError; end

    # Tokens did not form a valid PDF structure (unbalanced << >>,
    # missing endobj, malformed xref, etc.).
    class SyntaxError < ParseError
      # A stream declares more bytes than remain in the source.
      class StreamLengthExceeded < SyntaxError; end
    end

    # A PDF file violates the spec but Eikogram::Pdf recovered (or attempted to).
    # +recovered?+ tells the caller whether reconstruction succeeded.
    class MalformedPdfError < ParseError
      attr_reader :recovered

      def initialize(message, recovered: false, **)
        @recovered = recovered
        super(message, **)
      end

      def recovered? = @recovered
    end

    # Model -> bytes serialization failed.
    class SerializeError < Error; end

    # A stream filter (FlateDecode, LZWDecode, ...) failed to decode or
    # encode. Carries +filter_name+.
    class FilterError < Error
      attr_reader :filter_name

      def initialize(message, filter_name: nil)
        @filter_name = filter_name
        super(message)
      end
    end

    # Encryption setup, decryption, or encryption failed. Subclassed
    # further by the Encryption namespace as needed (DecryptionError,
    # UnsupportedEncryptionError).
    class EncryptionError < Error; end

    # PDF version requested or detected is not supported by Eikogram::Pdf.
    class UnsupportedVersionError < Error
      attr_reader :version

      def initialize(message, version: nil)
        @version = version
        super(message)
      end
    end

    # An indirect reference could not be resolved (dangling pointer,
    # wrong generation, free list, corrupt xref entry).
    class ObjectReferenceError < Error
      attr_reader :oid, :gen

      def initialize(message, oid: nil, gen: nil)
        @oid = oid
        @gen = gen
        super(message)
      end
    end

    # Content processing descended into Form XObjects past the configured
    # "content.max_form_depth" (+reason+ :depth), or a form invoked itself
    # directly or through nested forms (+reason+ :cycle). Carries the
    # +oid+ of the offending form (nil for a direct object) and the
    # nesting +depth+ reached.
    class XObjectNestingError < Error
      attr_reader :oid, :depth, :reason

      def initialize(message, oid: nil, depth: nil, reason: nil)
        @oid = oid
        @depth = depth
        @reason = reason
        super(message)
      end
    end

    # An Arlington predicate or field-level validation rule fired.
    # Carries +field_name+, +predicate_name+, and an optional +oid+ for diagnostics.
    class ValidationError < Error
      attr_reader :field_name, :predicate_name, :oid

      def initialize(message, field_name: nil, predicate_name: nil, oid: nil)
        @field_name = field_name
        @predicate_name = predicate_name
        @oid = oid
        super(message)
      end
    end
  end
end
