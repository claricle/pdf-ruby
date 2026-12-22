# frozen_string_literal: true

module Eikogram
  module Pdf
    # Model -> PDF bytes (COS values). Stateless; safe to share across
    # documents. Indirect-object aware: a +Model::Reference+ value is
    # emitted as `oid gen R`, not inlined.
    #
    # Streams are emitted only as part of an indirect object via the
    # +Writer+ (which handles `obj`/`endobj` framing); the Serializer's
    # job is to produce the COS-fragment bytes for the dict body, the
    # stream payload, etc.
    class Serializer
      attr_reader :encrypter, :compress_streams, :compress_min_size

      def initialize(encrypter: nil, compress_streams: false, compress_min_size: 256)
        @encrypter = encrypter
        @compress_streams = compress_streams
        @compress_min_size = compress_min_size.to_i
      end

      class << self
        def serialize(value, encrypter: nil, **)
          new(encrypter: encrypter, **).serialize(value)
        end
      end

      def serialize(value)
        case value
        when ::Integer then serialize_integer(value)
        when ::Float then serialize_real(value)
        when ::Symbol then serialize_name(value)
        when ::String then serialize_string(value)
        when true then "true"
        when false then "false"
        when nil then "null"
        when Eikogram::Pdf::Model::Reference then serialize_reference(value)
        when ::Array then serialize_array(value)
        when Eikogram::Pdf::Model::PdfArray then serialize_array(value.value)
        when ::Hash then serialize_dict(value)
        when Eikogram::Pdf::Model::Cos::Dictionary then serialize_dict(value.value)
        when Eikogram::Pdf::Model::Cos::Stream then serialize_dict(value.value)
        when Eikogram::Pdf::Model::Object then serialize(value.value)
        when Eikogram::Pdf::Model::Date then serialize_date_string(value)
        when Eikogram::Pdf::Model::Rectangle then serialize_array(value.to_a)
        when Eikogram::Pdf::Model::Matrix then serialize_array(value.to_a)
        else
          raise Eikogram::Pdf::SerializeError,
                "cannot serialise #{value.class}: #{value.inspect}"
        end
      end

      # Serialise an indirect object's body, including `oid gen obj`
      # header and (for streams) the stream payload. When an encrypter
      # is set, all strings in the object's dictionaries and the stream
      # payload are encrypted with the per-object key (s7.6.1) — pass
      # +skip_encryption:+ for objects that must stay readable: the
      # /Encrypt dictionary itself (s7.6.3) and cross-reference streams.
      def serialize_indirect(obj, skip_encryption: false)
        raise ArgumentError, "not indirect: #{obj.inspect}" unless obj.indirect?

        encrypt_strings = !skip_encryption && encrypter
        buffer = +""
        buffer << "#{obj.oid} #{obj.gen} obj\n"
        case obj
        when Eikogram::Pdf::Model::Cos::Stream
          dict_value = encrypt_strings ? Eikogram::Pdf::Encryption::ValueStrings.encrypt(obj.value, obj.oid, obj.gen, encrypter) : obj.value
          dict, payload = emit_stream(obj, dict_value, encrypter: encrypter && !skip_encryption ? encrypter : nil)
          buffer << dict
          buffer << "\nstream\n"
          buffer << payload
          buffer << "\nendstream\n"
        else
          value = encrypt_strings ? Eikogram::Pdf::Encryption::ValueStrings.encrypt(obj.value, obj.oid, obj.gen, encrypter) : obj.value
          buffer << serialize(value)
          buffer << "\n"
        end
        buffer << "endobj\n"
        buffer.force_encoding(Encoding::BINARY)
      end

      private

      # Build the dict body + payload for a stream object, applying
      # FlateDecode compression when enabled and the stream is large
      # enough to benefit, then encryption. Returns [dict_bytes,
      # payload_bytes]. Encryption is applied before /Length is
      # recorded: AESV2 grows the payload (IV + padding), so the
      # declared /Length must be computed from the final stored bytes
      # (s7.3.8.2 — filters first, then encryption).
      def emit_stream(stream_obj, dict_value = stream_obj.value, encrypter: nil)
        payload = stream_obj.stream
        hash = dict_value.dup
        existing_filter = hash[:Filter]

        if should_compress?(stream_obj, payload, existing_filter)
          compressed = compress_bytes(payload)
          if compressed.bytesize < payload.bytesize
            hash[:Filter] = combine_filters(existing_filter, :FlateDecode)
            payload = compressed
          end
        end

        payload = encrypter.encrypt_stream(payload, stream_obj.oid, stream_obj.gen) if encrypter
        hash[:Length] = payload.bytesize
        [serialize_dict(hash), payload]
      end

      def should_compress?(stream_obj, payload, existing_filter)
        return false unless @compress_streams
        return false if existing_filter # caller knows what they want
        return false if stream_obj.value[:Type] == :XRef # spec-recommended uncompressed
        return false if payload.bytesize < @compress_min_size

        true
      end

      def combine_filters(existing, new_filter)
        existing ? [existing, new_filter] : new_filter
      end

      def compress_bytes(bytes)
        require "zlib"
        wio = StringIO.new((+"").force_encoding(Encoding::BINARY))
        w = Zlib::Deflate.new(9)
        wio.write(w.deflate(bytes, Zlib::FINISH))
        w.close
        wio.string
      end

      def serialize_integer(n)
        n.to_s
      end

      def serialize_real(f)
        # Float#to_s preserves round trips, but PDF numbers cannot use
        # exponent notation. Move the decimal point without rounding.
        mantissa, exponent = f.to_s.split("e", 2)
        mantissa = mantissa.sub(/\.0+\z/, "")
        return mantissa unless exponent

        sign = mantissa.start_with?("-") ? "-" : ""
        whole, fraction = mantissa.delete_prefix("-").split(".", 2)
        digits = whole + fraction.to_s
        point = whole.length + exponent.to_i
        decimal = if point <= 0
                    "0.#{'0' * -point}#{digits}"
                  elsif point >= digits.length
                    digits.ljust(point, "0")
                  else
                    digits.insert(point, ".")
                  end
        sign + decimal
      end

      def serialize_name(sym)
        Eikogram::Pdf::Model::Cos::NameEncoding.encode(sym)
      end

      def serialize_string(str)
        bytes = if str.encoding == Encoding::UTF_8
                  Eikogram::Pdf::Model::Cos::StringEncoding.encode_text(str)
                else
                  str.dup.force_encoding(Encoding::BINARY)
                end
        body = bytes.gsub(/[\\()]/) { |c| "\\#{c}" }
        "(#{body})".b
      end

      def serialize_reference(ref)
        "#{ref.oid} #{ref.gen} R"
      end

      def serialize_array(arr)
        inner = arr.map { |v| serialize(v) }.join(" ")
        "[#{inner}]"
      end

      def serialize_dict(hash)
        inner = hash.each_with_object(+"") do |(k, v), buf|
          next if k == :Stream # not a real key, just metadata

          buf << serialize_name(k) << " " << serialize(v) << "\n"
        end
        "<<\n#{inner}>>".b
      end

      def serialize_dict_with_length(stream)
        # Always (re)set /Length to match the actual stream byte count.
        hash = stream.value.dup
        hash[:Length] = stream.stream.bytesize
        serialize_dict(hash)
      end

      def serialize_date_string(date)
        body = date.to_s
        "(#{body})".b
      end
    end
  end
end
