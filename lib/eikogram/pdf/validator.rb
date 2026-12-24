# frozen_string_literal: true

module Eikogram
  module Pdf
    # Pre-write document validation. Checks structural integrity before
    # serialization to prevent producing corrupt PDFs. Raises
    # Eikogram::Pdf::ValidationError with a descriptive message.
    module Validator
      class << self
        # Validate a document before writing. Returns true if valid,
        # raises Eikogram::Pdf::ValidationError otherwise.
        # @param document [Eikogram::Pdf::Document]
        # @return [true]
        def validate!(document)
          errors = validate(document)
          return true if errors.empty?

          raise Eikogram::Pdf::ValidationError, errors.join("; ")
        end

        # Returns an array of error strings. Malformed catalog or page-tree
        # types raise Eikogram::Pdf::ValidationError when validation cannot continue.
        # @return [Array<String>]
        def validate(document)
          errors = []
          check_catalog(document, errors)
          check_pages(document, errors)
          check_references(document, errors)
          errors
        end

        private

        def check_catalog(document, errors)
          catalog = document.catalog
          if catalog.nil?
            errors << "Document has no Catalog"
            return
          end

          unless catalog.is_a?(Eikogram::Pdf::Model::Cos::Dictionary)
            raise Eikogram::Pdf::ValidationError.new("Trailer /Root must resolve to a dictionary", field_name: :Root)
          end

          pages = catalog.value[:Pages]
          unless pages
            errors << "Catalog has no /Pages"
            return
          end

          root = document.resolve(pages)
          unless root.is_a?(Eikogram::Pdf::Model::Cos::Dictionary) || root.is_a?(::Hash)
            raise Eikogram::Pdf::ValidationError.new("Catalog /Pages must resolve to a dictionary", field_name: :Pages)
          end
        end

        def check_pages(document, errors)
          count = 0
          document.pages.each do |page|
            count += 1
            media_box = page.is_a?(Model::Type::Page) ? page.media_box : page.value[:MediaBox]
            unless media_box
              errors << "Page #{page.oid} has no /MediaBox"
            end
          end

          errors << "Document has no pages" if count.zero?
        end

        def check_references(document, errors)
          resolved = Set.new
          document.each_indirect_object { |obj| resolved << obj.oid }

          dangling = []
          document.each_indirect_object do |obj|
            walk_refs(obj.value) do |ref|
              unless resolved.include?(ref.oid)
                dangling << "object #{obj.oid} references #{ref.oid} #{ref.gen} R (unresolved)"
              end
            end
          end

          errors.concat(dangling.uniq.first(10))
        end

        def walk_refs(value, &block)
          case value
          when ::Hash
            value.each_value { |v| walk_refs(v, &block) }
          when ::Array, Eikogram::Pdf::Model::PdfArray
            value.each { |v| walk_refs(v, &block) }
          when Eikogram::Pdf::Model::Reference
            yield value
          end
        end
      end
    end
  end
end
