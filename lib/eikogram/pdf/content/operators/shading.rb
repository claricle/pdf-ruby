# frozen_string_literal: true

module Eikogram
  module Pdf
    module Content
      module Operator
        # Paint a named shading resource.
        class PaintShading < Base
          def self.name; "sh"; end
          def self.invoke(processor, name); processor.paint_shading(name); end
          register
        end
      end
    end
  end
end
