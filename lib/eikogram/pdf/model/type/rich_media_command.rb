# frozen_string_literal: true

module Eikogram
  module Pdf
    module Model
      module Type
        # Rich Media Command (s13.6.4). A command sent to a rich media
        # instance.
        class RichMediaCommand < Eikogram::Pdf::Model::Cos::Dictionary
          arlington_object "RichMediaCommand"
          def type; self[:Type]; end
          def command_name; self[:Cmd]; end
          def arguments; self[:Args]; end

          def has_arguments?
            !!arguments && (!arguments.is_a?(Array) || !arguments.empty?)
          end
        end
      end
    end
  end
end
