# frozen_string_literal: true

module Eikogram
  module Pdf
    module Task
      # Walks the resources of a page: the nearest inherited /Resources plus the
      # resources of nested Form XObjects (each Form visited once per walk).
      # Shared by the resource inventories (fonts, colour spaces, ...).
      class PageResources
        def initialize(document)
          @document = document
        end

        # Yields (name, value) for each entry of the given resource category
        # (e.g. :Font, :ColorSpace) reachable from the page.
        def each(page, category, &)
          pending = [inherited_resources(page)]
          seen = {}.compare_by_identity
          until pending.empty?
            resources = resource_dictionary(pending.pop)
            next if seen[resources]

            seen[resources] = true
            resource_dictionary(resources[category]).each_pair(&)
            resource_dictionary(resources[:XObject]).each_value do |ref|
              xobject = resource_dictionary(ref)
              pending << xobject[:Resources] if @document.resolve(xobject[:Subtype]) == :Form
            end
          end
        end

        def identity(object)
          if object.respond_to?(:oid) && object.oid.positive?
            [:indirect, object.oid]
          else
            [:direct, object.object_id]
          end
        end

        def dictionary(value)
          object = @document.resolve(value)
          object = object.value if object.is_a?(Eikogram::Pdf::Model::Cos::Dictionary)
          object.is_a?(Hash) ? object : {}
        end

        private

        def inherited_resources(page)
          seen = {}
          node = page
          while node
            key = identity(node)
            break if seen[key]

            seen[key] = true
            dict = dictionary(node)
            return dict[:Resources] unless dict[:Resources].nil?

            node = @document.resolve(dict[:Parent])
          end
          nil
        end

        def resource_dictionary(value)
          dictionary(value)
        rescue Eikogram::Pdf::Error
          # Only this branch is unreadable. Sibling resources may still be readable.
          {}
        end
      end
    end
  end
end
