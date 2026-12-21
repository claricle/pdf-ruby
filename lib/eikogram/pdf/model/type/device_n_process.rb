# frozen_string_literal: true

module Eikogram
  module Pdf
    module Model
      module Type
        # DeviceN Process (s8.6.6.4). Process colorant list.
        class DeviceNProcess < Eikogram::Pdf::Model::Cos::Dictionary
          arlington_object "DeviceNProcess"
          def color_space; self[:ColorSpace]; end
          def components; self[:Components]; end
        end
      end
    end
  end
end
