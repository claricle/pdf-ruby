# frozen_string_literal: true

module Eikogram
  module Pdf
    module Model
      module Type
        # Signature field lock (s12.7.6.5). Specifies which fields are
        # locked after signing.
        class SigFieldLock < Eikogram::Pdf::Model::Cos::Dictionary
          arlington_object "SigFieldLock"
          def action; self[:Action]&.to_sym; end
          def fields; self[:Fields]; end

          def all_locked?; action == :All; end
          def include_locked?; action == :Include; end
          def exclude_locked?; action == :Exclude; end

          def locked_field_names
            return [] unless include_locked? && fields

            arr = fields.is_a?(Eikogram::Pdf::Model::PdfArray) ? fields.to_a : fields
            arr.is_a?(Array) ? arr : []
          end
        end
      end
    end
  end
end
