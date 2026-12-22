# frozen_string_literal: true

module Eikogram
  module Pdf
    module Model
      module Type
        # Reset-form action (s12.7.6.3). Resets form fields to defaults.
        class ActionResetForm < Action
          arlington_object "ActionResetForm"
          register_subtype :ResetForm

          def fields; self[:Fields]; end

          def include_exclude?
            !!self[:Flags] && self[:Flags].anybits?(1)
          end

          def has_field_list?
            !!fields && (!fields.is_a?(Array) || !fields.empty?)
          end
        end
      end
    end
  end
end
