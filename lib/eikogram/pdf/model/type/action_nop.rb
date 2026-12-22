# frozen_string_literal: true

module Eikogram
  module Pdf
    module Model
      module Type
        # NOP action (PDF 1.2 deprecated). No-op placeholder.
        class ActionNOP < Action
          arlington_object "ActionNOP"
          register_subtype :NOP
        end
      end
    end
  end
end
