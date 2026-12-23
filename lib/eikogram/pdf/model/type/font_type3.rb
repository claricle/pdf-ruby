# frozen_string_literal: true

module Eikogram
  module Pdf
    module Model
      module Type
        # Type 3 glyph font (s9.6.5). /Subtype /Type3, /CharProcs,
        # /Resources, /FontBBox, /FontMatrix, /Encoding, /Widths.
        class FontType3 < Eikogram::Pdf::Model::Type::Font
          arlington_object "FontType3"
        end
      end
    end
  end
end
