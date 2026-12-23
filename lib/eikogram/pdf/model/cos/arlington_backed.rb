# frozen_string_literal: true

module Eikogram
  module Pdf
    module Model
      module Cos
        # Shared Arlington TSV binding for COS container classes.
        # Cos::Dictionary extends this and merges field definitions via
        # define_field; Model::PdfArray extends it and keeps the
        # positional definition for element-type lookup. Either way the
        # class is registered in Eikogram::Pdf::Model::Type.arlington_registry
        # so field-link resolution can find it.
        module ArlingtonBacked
          # Pull the named Arlington TSV. Idempotent per Ractor. Silently
          # no-ops when the Arlington layer or the TSV is unavailable, so
          # hand-coded subclasses still work.
          def arlington_object(name, version: "latest")
            return if arlington_loaded_for?(name)
            return unless arlington_available?

            definition = Eikogram::Pdf::Arlington::Loader.object_definition(name, version: version)
            return unless definition

            # Written once: a worker Ractor materializing the same declaration
            # must not rewrite the class ivar (that raises IsolationError).
            @arlington_object_name = name.freeze unless arlington_object_name
            arlington_mark_loaded(name)
            Eikogram::Pdf::Model::Type.register_arlington(name, self) if Eikogram::Pdf::Model.const_defined?(:Type)
            apply_arlington_definition(definition)
          end

          # The declared TSV name, or nil when the class declares none.
          #
          # GLOBAL READ-ONLY: written once at class definition and holding a
          # frozen String, so every Ractor reads the same declaration.
          def arlington_object_name
            @arlington_object_name
          end

          # Materialize the declared TSV in the CURRENT Ractor when it has
          # not materialized it yet. The parsed definition is CONTEXT (it
          # holds mutable value objects), so each Ractor derives its own.
          def arlington_materialize
            return if Eikogram::Pdf.context.arlington_loaded_name(self)
            return unless arlington_object_name

            arlington_object(arlington_object_name)
          end
          private :arlington_materialize

          def arlington_loaded_for?(arlington_name)
            Eikogram::Pdf.context.arlington_loaded_name(self) == arlington_name
          end
          private :arlington_loaded_for?

          def arlington_mark_loaded(name)
            Eikogram::Pdf.context.set_arlington_loaded_name(self, name)
          end
          private :arlington_mark_loaded

          def arlington_available?
            Eikogram::Pdf.const_defined?(:Arlington) &&
              Eikogram::Pdf::Arlington.const_defined?(:Loader)
          rescue StandardError
            false
          end
          private :arlington_available?

          # Hook: containers override to consume the definition.
          def apply_arlington_definition(_definition); end
          private :apply_arlington_definition
        end
      end
    end
  end
end
