# frozen_string_literal: true

module Eikogram
  module Pdf
    class CLI
      module Files
        module_function

        def call(path)
          doc = Eikogram::Pdf::Document.open(path)
          puts "Embedded files:"
          doc.files.each { |f| puts "  #{f}" }
          true
        end
      end
    end
  end
end
