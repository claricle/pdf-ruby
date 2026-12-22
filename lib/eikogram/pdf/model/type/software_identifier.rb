# frozen_string_literal: true

module Eikogram
  module Pdf
    module Model
      module Type
        # Software Identifier (s13.3.5.5). Identifies a player for
        # media rendering.
        class SoftwareIdentifier < Eikogram::Pdf::Model::Cos::Dictionary
          arlington_object "SoftwareIdentifier"
          def type; self[:Type]; end
          def u; self[:U]; end
          def l; self[:L]; end

          def has_version?
            !!u && !!l
          end
        end
      end
    end
  end
end
