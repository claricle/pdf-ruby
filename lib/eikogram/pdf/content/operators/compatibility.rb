# frozen_string_literal: true

module Eikogram
  module Pdf
    module Content
      module Operator
        # Bracket content containing optional extension operators.
        class BeginCompatibility < NoArg
          def self.name; "BX"; end
          def self.invoke(processor, *); processor.begin_compatibility; end
          register
        end

        class EndCompatibility < NoArg
          def self.name; "EX"; end
          def self.invoke(processor, *); processor.end_compatibility; end
          register
        end
      end
    end
  end
end
