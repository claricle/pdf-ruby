# frozen_string_literal: true

module Eikogram
  module Pdf
    module Content
      module Operator
        # Type 3 glyph displacement, optionally with a bounding box.
        class GlyphWidth < Base
          def self.name; "d0"; end

          def self.invoke(processor, wx, wy)
            processor.glyph_width(wx, wy)
          end
          register
        end

        class GlyphWidthAndBoundingBox < Base
          def self.name; "d1"; end

          def self.invoke(processor, wx, wy, llx, lly, urx, ury)
            processor.glyph_width(wx, wy, [llx, lly, urx, ury])
          end
          register
        end
      end
    end
  end
end
