# frozen_string_literal: true

module Eikogram
  module Pdf
    module Content
      # Operator catalogue. Each PDF content operator (`q`, `m`, `Tj`,
      # ...) is implemented by a subclass of +Operator::Base+ that
      # registers itself in +REGISTRY+ at file load.
      #
      # Adding a new operator = adding one subclass + `register`. No
      # switch edits (open/closed). Mirrors the postscript gem's
      # Model::Operators pattern.
      module Operator
        # Referenced directly by the Parser for BI ... ID ... EI
        # sequences; the remaining operator classes load via
        # eager_load! / Operator[].
        autoload :BeginInlineImage, "eikogram/pdf/content/operators/inline_image"
        autoload :EndInlineImage, "eikogram/pdf/content/operators/inline_image"

        # The operator catalogue is CONTEXT: a per-Ractor table seeded from
        # the published global read-only catalogue, so the registrations made
        # while the library loaded reach every Ractor without sharing a
        # mutable Hash (a class-level ivar raises Ractor::IsolationError in a
        # worker Ractor).
        REGISTRY_KEY = :content_operators
        private_constant :REGISTRY_KEY

        class << self
          def registry
            Eikogram::Pdf.context.registry(REGISTRY_KEY)
          end

          def register(name, klass)
            Eikogram::Pdf.context.register(REGISTRY_KEY, name.to_s, klass)
          end

          def [](name)
            key = name.to_s
            result = registry[key]
            return result if result

            # Lazy-load on miss: trigger eager_load! which populates
            # the registry, then retry.
            eager_load! unless Eikogram::Pdf.context.loaded?(REGISTRY_KEY)
            registry[key]
          end

          def names
            registry.keys
          end

          # Force-load all operator implementations so register calls
          # fire and populate the registry. Idempotent per Ractor.
          def eager_load!
            return if Eikogram::Pdf.context.loaded?(REGISTRY_KEY)

            Eikogram::Pdf::Content::Operators.constants.each do |c|
              Eikogram::Pdf::Content::Operators.const_get(c)
            rescue NameError
              # Skip modules that don't resolve.
            end
            Eikogram::Pdf.context.mark_loaded(REGISTRY_KEY)
          end
        end

        # Base class. Subclasses override +name+ and optionally
        # +invoke+ (read-side effect on the Processor) and +serialize+
        # (write-side emit).
        class Base
          class << self
            def name
              raise NotImplementedError, "#{self} must define self.name"
            end

            def register
              Operator.register(self.name, self)
            end

            # Default serialize: join operands with spaces and append
            # the operator keyword.
            def serialize(serializer, *operands)
              prefix = operands.empty? ? +"#{name}\n" : +""
              unless operands.empty?
                prefix << operands.map { |o| serializer.serialize(o) }.join(" ")
                prefix << " #{name}\n"
              end
              prefix
            end

            # Read-side: default no-op. Subclasses override to mutate
            # processor.graphics_state (or do painting / text / etc.).
            def invoke(_processor, *_operands); end
          end
        end

        # Convenience subclass for operators that take no operands and
        # have a fixed serialization.
        class NoArg < Base
          class << self
            def serialize(_serializer, *_operands)
              "#{name}\n"
            end
          end
        end
      end
    end
  end
end
