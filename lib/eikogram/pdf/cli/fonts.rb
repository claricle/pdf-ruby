# frozen_string_literal: true

module Eikogram
  module Pdf
    class CLI
      module Fonts
        module_function

        # Lists the fonts the document's pages reference, one row per font:
        # name, subtype, embedded/referenced, font program type, 1-based pages.
        def call(path)
          doc = Eikogram::Pdf::Document.open(path)
          puts "Fonts:"
          Eikogram::Pdf::Task::FontInventory.call(doc).each { |entry| puts "  #{row(entry)}" }
          true
        end

        def row(entry)
          name = [entry.subset_tag, entry.base_font].compact.join("+")
          [
            name.empty? ? "-" : name,
            entry.subtype || "-",
            entry.embedded ? "embedded" : "referenced",
            entry.font_program || "-",
            "pages #{entry.page_indices.map { |index| index + 1 }.join(',')}",
          ].join("\t")
        end
      end
    end
  end
end
