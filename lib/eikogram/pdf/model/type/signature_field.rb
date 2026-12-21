# frozen_string_literal: true

module Eikogram
  module Pdf
    module Model
      module Type
        class SignatureField < Field
          arlington_object "FieldSig"
          def value; self[:V]; end
          def lock; self[:Lock]; end
          def seed_value; self[:SV]; end

          def signed?
            value && value[:Contents]
          end
        end
      end
    end
  end
end
