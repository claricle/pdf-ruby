# frozen_string_literal: true

module Eikogram
  module Pdf
    # Image loaders: build a +Type::XObjectImage+ (or +Type::XObjectForm+
    # for PDF) from a JPEG, PNG, or PDF source. Each loader is a module
    # under +ImageLoader::*+ with a +call(document, io, **opts)+
    # class method that returns an image object or nil if it can't
    # handle the format.
    module ImageLoader
      autoload :JPEG, "eikogram/pdf/image_loader/jpeg"
      autoload :PNG, "eikogram/pdf/image_loader/png"
      autoload :PDF, "eikogram/pdf/image_loader/pdf"
      autoload :TIFF, "eikogram/pdf/image_loader/tiff"
      autoload :GIF, "eikogram/pdf/image_loader/gif"

      REGISTRY_KEY = :image_loaders
      private_constant :REGISTRY_KEY

      class << self
        # The loader chain is CONTEXT: per Ractor, seeded from the published
        # global read-only chain.
        def loaders
          Eikogram::Pdf.context.ordered_registry(REGISTRY_KEY)
        end

        # Register a loader. Loaders are tried in registration order;
        # first non-nil return wins.
        def register(loader)
          Eikogram::Pdf.context.register_last(REGISTRY_KEY, loader)
        end

        # Build an image XObject from +io+ (IO, file path, or bytes).
        # Iterates registered loaders until one matches.
        def load(document, io, **opts)
          bytes = read_bytes(io)
          loaders.each do |loader|
            result = loader.call(document, bytes, **opts)
            return result if result
          end
          raise Eikogram::Pdf::Error,
                "no image loader matched (unknown or unrecognised format)"
        end

        def reset!
          Eikogram::Pdf.context.clear_ordered_registry(REGISTRY_KEY)
        end

        private

        def read_bytes(io)
          case io
          when IO, StringIO then io.read
          when ::String
            looks_like_path?(io) ? File.binread(io) : io.b
          else
            io.to_s.b
          end
        end

        def looks_like_path?(s)
          return false if s.bytesize > 4096 || s.encoding == Encoding::BINARY
          return false if s.bytes.any? { |b| b == 0 || b < 9 || (b > 13 && b < 32) }

          File.exist?(s)
        end
      end

      register JPEG
      register PNG
    end
  end
end
