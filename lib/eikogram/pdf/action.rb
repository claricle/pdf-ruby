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

      class << self
        def registry
          @registry ||= {}
        end

        def register(name, klass)
          registry[name.to_sym] = klass
        end

        def [](name)
          key = name.to_sym
          result = registry[key]
          return result if result

          # Lazy-load on miss: trigger autoload of GoTo which loads
          # the entire types.rb file and registers all subtypes.
          GoTo unless @loaded
          @loaded = true
          registry[key]
        end

        def types
          GoTo unless @loaded
          @loaded = true
          registry.keys
        end
      end
    end
  end
end
