# frozen_string_literal: true

module Eikogram
  module Pdf
    class CLI
      module Resources
        module_function

        # Lists the colour spaces and the Image/Form XObjects the document's
        # pages reference, one tab-separated row each, with 1-based pages.
        def call(path)
          doc = Eikogram::Pdf::Document.open(path)
          puts "Color spaces:"
          Eikogram::Pdf::Task::ColorSpaceInventory.call(doc).each { |entry| puts "  #{color_space_row(entry)}" }
          puts "XObjects:"
          Eikogram::Pdf::Task::XObjectInventory.call(doc).each { |entry| puts "  #{xobject_row(entry)}" }
          true
        end

        def color_space_row(entry)
          [
            entry.name,
            entry.family || "-",
            "#{entry.components || '?'} components",
            pages(entry),
          ].join("\t")
        end

        def xobject_row(entry)
          details = if entry.kind == :Image
                      "#{entry.width}x#{entry.height}"
                    else
                      entry.bbox ? "bbox #{entry.bbox.join(' ')}" : "-"
                    end
          [
            entry.oid ? "obj #{entry.oid}" : "-",
            entry.kind || "-",
            details,
            pages(entry),
          ].join("\t")
        end

        def pages(entry)
          "pages #{entry.page_indices.map { |index| index + 1 }.join(',')}"
        end
      end
    end
  end
end
