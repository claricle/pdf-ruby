# frozen_string_literal: true

module Eikogram
  module Pdf
    module Model
      module Type
        # DeviceN Mixing Hints (s8.6.6.5). Per-colorant device hints.
        class DeviceNMixingHints < Eikogram::Pdf::Model::Cos::Dictionary
          arlington_object "DeviceNMixingHints"
          def solidities; self[:Solidities]; end
          def dot_gain; self[:DotGain]; end

          def has_solidities?
            !!solidities
          end
        end
      end
    end
  end
end
