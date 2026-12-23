# frozen_string_literal: true

module Eikogram
  module Pdf
    module Arlington
      module Predicate
        # Registry of `fn:Name` predicate implementations. Each module
        # under Functions implements one or more predicates and
        # registers them on load via `register`.
        module Functions
          # The predicate registry is CONTEXT: a per-Ractor table seeded from
          # the published global read-only table (a class-level ivar raises
          # Ractor::IsolationError in a worker Ractor).
          REGISTRY_KEY = :arlington_predicates
          private_constant :REGISTRY_KEY

          autoload :VersionPredicates, "eikogram/pdf/arlington/predicate/functions/version"
          autoload :PresencePredicates, "eikogram/pdf/arlington/predicate/functions/presence"
          autoload :LogicalPredicates, "eikogram/pdf/arlington/predicate/functions/logical"
          autoload :ArithmeticPredicates, "eikogram/pdf/arlington/predicate/functions/arithmetic"
          autoload :ReferencePredicates, "eikogram/pdf/arlington/predicate/functions/reference"
          autoload :FilePredicates, "eikogram/pdf/arlington/predicate/functions/file"

          class << self
            def registry
              eager_load! unless Eikogram::Pdf.context.loaded?(REGISTRY_KEY)
              Eikogram::Pdf.context.registry(REGISTRY_KEY)
            end

            def register(name, &block)
              Eikogram::Pdf.context.register(REGISTRY_KEY, name.to_s, block)
            end

            def clear!
              Eikogram::Pdf.context.clear_registry(REGISTRY_KEY)
            end

            # Force-load all function groups so register calls fire.
            # Idempotent per Ractor.
            def eager_load!
              return if Eikogram::Pdf.context.loaded?(REGISTRY_KEY)

              constants.each do |c|
                const_get(c)
              rescue NameError, LoadError
                # Skip autoload targets that don't define a class
                # or whose file doesn't exist yet.
              end
              Eikogram::Pdf.context.mark_loaded(REGISTRY_KEY)
            end
          end
        end
      end
    end
  end
end
