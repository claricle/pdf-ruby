# frozen_string_literal: true

module Eikogram
  module Pdf
    module Task
      # Inventory Image and Form XObjects reachable from page resources,
      # including those inside nested Forms. Page indices are zero-based resource
      # usage, independent of the Do operators in the content streams.
      #
      # One entry per distinct XObject (by indirect identity), like FontInventory.
      # An XObject that cannot be read stays listed with nil details.
      class XObjectInventory
        Entry = Struct.new(:oid, :kind, :width, :height, :bits_per_component,
                           :color_space, :filters, :smask, :bbox,
                           :group, :group_color_space, :isolated, :knockout,
                           :page_indices, keyword_init: true)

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
            @resources.each(page, :XObject) do |_name, xobject|
              key = @resources.identity(xobject)
              entry = entries[key] ||= describe(xobject)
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

        def describe(xobject)
          entry = Entry.new(page_indices: [])
          entry.oid = xobject.oid if xobject.is_a?(Eikogram::Pdf::Model::Reference)
          object = @document.resolve(xobject)
          entry.oid ||= object.oid if object.is_a?(Eikogram::Pdf::Model::Object) && object.indirect?
          dict = @resources.dictionary(object)
          kind = direct(dict[:Subtype])
          entry.kind = kind if %i[Image Form].include?(kind)
          case entry.kind
          when :Image then fill_image(entry, dict)
          when :Form then fill_form(entry, dict)
          end
          entry
        rescue Eikogram::Pdf::Error
          # Keep the resource visible even if an object cannot be read.
          entry
        end

        def fill_image(entry, dict)
          entry.width = integer(dict[:Width])
          entry.height = integer(dict[:Height])
          entry.bits_per_component = integer(dict[:BitsPerComponent])
          entry.color_space = family(dict[:ColorSpace])
          entry.filters = filters(dict[:Filter])
          entry.smask = !dict[:SMask].nil?
        end

        def fill_form(entry, dict)
          entry.filters = filters(dict[:Filter])
          bbox = direct(dict[:BBox])
          entry.bbox = bbox.map { |n| direct(n) }.freeze if bbox.is_a?(Array)
          group = @resources.dictionary(dict[:Group])
          return if group.empty?

          subtype = direct(group[:S])
          entry.group = subtype if subtype.is_a?(Symbol)
          entry.group_color_space = family(group[:CS])
          entry.isolated = direct(group[:I]) == true
          entry.knockout = direct(group[:K]) == true
        end

        def filters(value)
          value = direct(value)
          names = value.is_a?(Array) ? value : [value]
          names.map { |name| direct(name) }.grep(Symbol).freeze
        end

        def family(value)
          value = direct(value)
          value = direct(value.first) if value.is_a?(Array)
          value if value.is_a?(Symbol)
        end

        def integer(value)
          value = direct(value)
          value if value.is_a?(Integer)
        end

        # Any PDF value may be indirect: resolve it and unwrap the scalar or
        # array wrapper.
        def direct(value)
          value = @document.resolve(value)
          return value.value if value.is_a?(Eikogram::Pdf::Model::Object) && !value.is_a?(Eikogram::Pdf::Model::Cos::Dictionary)

          value
        end
      end
    end
  end
end
