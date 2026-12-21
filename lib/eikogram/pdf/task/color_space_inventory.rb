# frozen_string_literal: true

module Eikogram
  module Pdf
    module Task
      # Inventory colour spaces reachable from page resources, including nested
      # Forms. Page indices are zero-based resource usage, independent of the
      # colour operators in the content streams.
      #
      # One entry per distinct (resource name, colour space description).
      class ColorSpaceInventory
        Entry = Struct.new(:name, :family, :components, :icc_n, :alternate,
                           :base, :colorant_names, :page_indices, keyword_init: true)

        DEVICE_COMPONENTS = { DeviceGray: 1, DeviceRGB: 3, DeviceCMYK: 4,
                              CalGray: 1, CalRGB: 3, Lab: 3 }.freeze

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
            @resources.each(page, :ColorSpace) do |name, value|
              entry = describe(name, value)
              key = entry.to_h.except(:page_indices)
              entry = entries[key] ||= entry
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

        def describe(name, value)
          entry = Entry.new(name: name.to_s.dup.freeze, page_indices: [])
          parts = parts_of(value)
          entry.family = family_of(parts)
          fill(entry, entry.family, parts)
          entry
        rescue Eikogram::Pdf::Error
          # Keep the resource visible even if an object cannot be read.
          entry
        end

        def fill(entry, family, parts)
          entry.components = DEVICE_COMPONENTS[family]
          case family
          when :ICCBased then fill_icc(entry, parts)
          when :Separation then fill_tint(entry, parts, [colorant(parts[1])].compact)
          when :DeviceN then fill_tint(entry, parts, colorants(parts[1]))
          when :Indexed then fill_indexed(entry, parts)
          when :Pattern then fill_pattern(entry, parts)
          end
          entry.colorant_names&.freeze
        end

        def fill_icc(entry, parts)
          count = icc_count(parts)
          entry.icc_n = entry.components = count unless count.nil?
          alternate = @resources.dictionary(parts[1])[:Alternate]
          entry.alternate = family_of(parts_of(alternate)) unless alternate.nil?
        end

        def fill_tint(entry, parts, names)
          entry.colorant_names = names
          entry.components = names.size
          entry.alternate = family_of(parts_of(parts[2]))
        end

        def fill_indexed(entry, parts)
          entry.components = 1
          entry.base = family_of(parts_of(parts[1]))
        end

        def fill_pattern(entry, parts)
          return if parts[1].nil?

          base = parts_of(parts[1])
          entry.base = family_of(base)
          # A Pattern cannot be its own base; skipping it also stops cycles.
          return if entry.base == :Pattern

          # The base's count is worked out exactly as for a top-level space.
          described = Entry.new
          fill(described, entry.base, base)
          entry.components = described.components
        end

        def icc_count(parts)
          count = direct(@resources.dictionary(parts[1])[:N])
          count if count.is_a?(Integer)
        end

        # Any PDF value may be indirect: resolve it and unwrap the scalar or
        # array wrapper. Dictionaries go through PageResources#dictionary.
        def direct(value)
          value = @document.resolve(value)
          return value.value if value.is_a?(Eikogram::Pdf::Model::Object) && !value.is_a?(Eikogram::Pdf::Model::Cos::Dictionary)

          value
        end

        # A colour space is a name or an array whose first element is the family.
        def parts_of(value)
          value = direct(value)
          value.is_a?(Array) ? value : [value]
        end

        def family_of(parts)
          family = direct(parts.first)
          family.is_a?(Symbol) ? family : nil
        end

        def colorant(value)
          name = direct(value)
          name.to_s.dup.freeze if name.is_a?(Symbol) || name.is_a?(String)
        end

        def colorants(value)
          names = parts_of(value)
          names.filter_map { |name| colorant(name) }
        end
      end
    end
  end
end
