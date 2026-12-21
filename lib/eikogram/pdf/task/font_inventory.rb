# frozen_string_literal: true

module Eikogram
  module Pdf
    module Task
      # Inventory fonts reachable from page resources, including nested Forms.
      # Page indices are zero-based resource usage, independent of text operators.
      class FontInventory
        Entry = Struct.new(:base_font, :subset_tag, :subtype, :embedded,
                           :font_program, :page_indices, keyword_init: true)

        def self.call(document)
          new(document).call
        end

        def initialize(document)
          @document = document
          @resources = PageResources.new(document)
        end

        def call
          entries = {}
          @document.pages.each_with_index do |page, index|
            @resources.each(page, :Font) do |_name, font|
              key = @resources.identity(font)
              entry = entries[key] ||= describe_font(font)
              entry.page_indices << index unless entry.page_indices.last == index
            end
          end
          entries.each_value do |entry|
            entry.page_indices.freeze
            entry.freeze
          end
          entries.values
        end

        private

        def describe_font(reference)
          entry = Entry.new(embedded: false, page_indices: [])
          value = @resources.dictionary(reference)
          name = @document.resolve(value[:BaseFont])
          if name.is_a?(Symbol) || name.is_a?(String)
            tag, base = name.to_s.match(/\A([A-Z]{6})\+(.+)\z/)&.captures
            entry.base_font = (base || name.to_s).dup.freeze
            entry.subset_tag = tag&.freeze
          end
          subtype = @document.resolve(value[:Subtype])
          return entry unless subtype.is_a?(Symbol)

          font = font_model(value, subtype)
          embedded = font.embedded?
          program = font.font_program
          entry.subtype = subtype
          entry.embedded = embedded
          entry.font_program = program
          entry
        rescue StandardError
          # Keep the resource visible even if resolution or classification fails.
          entry
        end

        def font_model(value, subtype)
          value = value.dup
          if subtype == :Type0
            descendants = @document.resolve(value[:DescendantFonts])
            descendants = descendants.value if descendants.is_a?(Eikogram::Pdf::Model::PdfArray)
            if descendants.is_a?(Array) && !descendants.empty?
              # Parsed CIDFonts are generic dictionaries. Supply the typed view
              # expected by Font#font_program without modifying the source object.
              value[:DescendantFonts] = [typed_font(@resources.dictionary(descendants.first))]
            end
          end
          typed_font(value)
        end

        def typed_font(value)
          value = value.dup
          descriptor = @document.resolve(value[:FontDescriptor])
          if descriptor.is_a?(Hash)
            value[:FontDescriptor] = @document.wrap(descriptor.dup)
          end
          @document.wrap(value, type: Eikogram::Pdf::Model::Type::Font)
        end
      end
    end
  end
end
