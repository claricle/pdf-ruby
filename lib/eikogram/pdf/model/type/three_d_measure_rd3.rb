# frozen_string_literal: true

module Eikogram
  module Pdf
    module Model
      module Type
        # 3D Radial Distance measure (RD3, s13.6.4).
        class ThreeDMeasureRD3 < ThreeDMeasure
          arlington_object "3DMeasureRD3"
          def annotation1; self[:A1]; end
          def annotation2; self[:A2]; end
          def distance; self[:D]; end
        end
      end
    end
  end
end
