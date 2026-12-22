# frozen_string_literal: true

module Eikogram
  module Pdf
    module Model
      module Type
        # 3D Units (s13.6.4). Scaling factor and unit name for 3D measures.
        class ThreeDUnits < Eikogram::Pdf::Model::Cos::Dictionary
          arlington_object "3DUnits"
          def type; self[:Type]; end
          def unit_name; self[:U]; end
          def scale_factor; self[:SF]; end

          def has_scale_factor?
            !!scale_factor
          end
        end
      end
    end
  end
end
