# frozen_string_literal: true

module Eikogram
  module Pdf
    module Model
      module Type
        # Type0 (composite) font (s9.7). Outer font that wraps a CIDFont.
        class FontType0 < Eikogram::Pdf::Model::Type::Font
          arlington_object "FontType0"
        end
      end
    end
  end
end
