# frozen_string_literal: true

module Eikogram
  module Pdf
    # Actions (ISO 32000-2 §12.6). An action specifies an interactive
    # behavior: jump to a destination, open a URI, launch an app, etc.
    #
    # Each action type is a value object that serializes to a PDF action
    # dictionary with /S (action type) and type-specific keys.
    module Action
      autoload :Base, "eikogram/pdf/action/base"
      # Each action builder class lives in types.rb but is referenced
      # directly by callers. Autoload from that file.
      autoload :GoTo, "eikogram/pdf/action/types"
      autoload :URI, "eikogram/pdf/action/types"
      autoload :Launch, "eikogram/pdf/action/types"
      autoload :Named, "eikogram/pdf/action/types"
      autoload :GoToR, "eikogram/pdf/action/types"
      autoload :SubmitForm, "eikogram/pdf/action/types"
      autoload :ResetForm, "eikogram/pdf/action/types"
      autoload :JavaScript, "eikogram/pdf/action/types"
      autoload :Hide, "eikogram/pdf/action/types"
      autoload :ImportData, "eikogram/pdf/action/types"
      autoload :SetOCGState, "eikogram/pdf/action/types"
      autoload :Trans, "eikogram/pdf/action/types"
      autoload :GoToE, "eikogram/pdf/action/types"

      # The action-type registry is CONTEXT: a per-Ractor table seeded from the
      # published global read-only table (a class-level ivar raises
      # Ractor::IsolationError in a worker Ractor).
      REGISTRY_KEY = :actions
      private_constant :REGISTRY_KEY

      class << self
        def registry
          Eikogram::Pdf.context.registry(REGISTRY_KEY)
        end

        def register(name, klass)
          Eikogram::Pdf.context.register(REGISTRY_KEY, name.to_sym, klass)
        end

        def [](name)
          key = name.to_sym
          result = registry[key]
          return result if result

          # Lazy-load on miss: trigger autoload of GoTo which loads
          # the entire types.rb file and registers all subtypes.
          GoTo unless Eikogram::Pdf.context.loaded?(REGISTRY_KEY)
          Eikogram::Pdf.context.mark_loaded(REGISTRY_KEY)
          registry[key]
        end

        def types
          GoTo unless Eikogram::Pdf.context.loaded?(REGISTRY_KEY)
          Eikogram::Pdf.context.mark_loaded(REGISTRY_KEY)
          registry.keys
        end
      end
    end
  end
end
