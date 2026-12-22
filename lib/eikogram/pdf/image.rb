# frozen_string_literal: true

module Eikogram
  module Pdf
    # Image-related utilities. Image *loaders* (JPEG/PNG/PDF) live under
    # Eikogram::Pdf::ImageLoader; this module hosts higher-level operations on
    # already-embedded image XObjects: audit (metadata extraction) and
    # downsampling (pure-Ruby nearest-neighbour for FlateDecode-encoded
    # pixel data).
    module Image
      autoload :Audit, "eikogram/pdf/image/audit"
      autoload :Downsampler, "eikogram/pdf/image/downsampler"
    end
  end
end
