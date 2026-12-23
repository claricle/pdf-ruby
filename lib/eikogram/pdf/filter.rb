# frozen_string_literal: true

module Eikogram
  module Pdf
    # Stream filter pipeline (s7.4). Each filter is a stateless class
    # with `decoder(bytes, parms, document)` and `encoder(bytes, parms,
    # document)` class methods, registered via `register_as`.
    module Filter
      autoload :Base, "eikogram/pdf/filter/base"
      autoload :FlateDecode, "eikogram/pdf/filter/flate_decode"
      autoload :ASCIIHexDecode, "eikogram/pdf/filter/ascii_hex_decode"
      autoload :ASCII85Decode, "eikogram/pdf/filter/ascii_85_decode"
      autoload :LZWDecode, "eikogram/pdf/filter/lzw_decode"
      autoload :RunLengthDecode, "eikogram/pdf/filter/run_length_decode"
      autoload :Crypt, "eikogram/pdf/filter/crypt"
      autoload :DCTDecode, "eikogram/pdf/filter/dct_decode"
      autoload :JPXDecode, "eikogram/pdf/filter/jpx_decode"
      autoload :CCITTFaxDecode, "eikogram/pdf/filter/ccitt_fax_decode"
      autoload :JBIG2Decode, "eikogram/pdf/filter/jbig2_decode"
      autoload :BrotliDecode, "eikogram/pdf/filter/brotli_decode"
      autoload :PNGPredictor, "eikogram/pdf/filter/png_predictor"

      # The filter catalogue is CONTEXT: a per-Ractor table seeded from the
      # published global read-only catalogue (a class-level ivar raises
      # Ractor::IsolationError in a worker Ractor).
      REGISTRY_KEY = :filters
      private_constant :REGISTRY_KEY

      class << self
        def registry
          Eikogram::Pdf.context.registry(REGISTRY_KEY)
        end

        def register(name, klass)
          Eikogram::Pdf.context.register(REGISTRY_KEY, name.to_s, klass)
        end

        def [](name)
          registry[name.to_s]
        end

        # Force-load all filter implementations so register_as calls
        # fire and populate the registry. Idempotent per Ractor.
        def eager_load!
          return if Eikogram::Pdf.context.loaded?(REGISTRY_KEY)

          constants.each do |c|
            const_get(c)
          rescue NameError
            # Skip autoload targets that don't define a class.
          end
          Eikogram::Pdf.context.mark_loaded(REGISTRY_KEY)
        end

        def apply(bytes, filters:, parms:, direction:, document: nil)
          eager_load!
          return bytes if filters.empty?

          case direction
          when :decode then decode_chain(bytes, filters, parms, document)
          when :encode then encode_chain(bytes, filters, parms, document)
          else raise ArgumentError, "unknown direction #{direction.inspect}"
          end
        end

        private

        def decode_chain(bytes, filters, parms, document)
          filters.each_with_index.reduce(bytes.dup) do |acc, (filter, i)|
            klass = self[filter] or raise Eikogram::Pdf::FilterError.new(
              "unknown filter #{filter.inspect}", filter_name: filter.to_s
            )
            klass.decoder(acc, parms[i], document)
          end
        end

        def encode_chain(bytes, filters, _parms, document)
          filters.reverse_each.reduce(bytes.dup) do |acc, filter|
            klass = self[filter] or raise Eikogram::Pdf::FilterError.new(
              "unknown filter #{filter.inspect}", filter_name: filter.to_s
            )
            klass.encoder(acc, nil, document)
          end
        end
      end
    end
  end
end
