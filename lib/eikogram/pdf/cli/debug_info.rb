# frozen_string_literal: true

module Eikogram
  module Pdf
    class CLI
      module UdebugUinfo
        module_function

        def call(path, **opts)
          doc = Eikogram::Pdf::Document.open(path)
          yield doc if block_given?
          output = opts[:output] || path
          doc.write(output)
          puts "Processed: #{output}"
          true
        end
      end
    end
  end
end
