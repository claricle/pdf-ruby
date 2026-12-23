# frozen_string_literal: true

module Eikogram
  module Pdf
    # Annotation types (ISO 32000-2 §12.5). Each subtype is a thin builder
    # that produces a correctly-shaped annotation dictionary and registers
    # itself in the +Annotation::REGISTRY+ for open/closed extensibility.
    module Annotation
      autoload :Base, "eikogram/pdf/annotation/base"
      autoload :Types, "eikogram/pdf/annotation/types"
      # Each annotation builder class lives in types.rb. Autoload from
      # that file so direct class references work.
      autoload :Text, "eikogram/pdf/annotation/types"
      autoload :Link, "eikogram/pdf/annotation/types"
      autoload :FreeText, "eikogram/pdf/annotation/types"
      autoload :Stamp, "eikogram/pdf/annotation/types"
      autoload :Popup, "eikogram/pdf/annotation/types"
      autoload :FileAttachment, "eikogram/pdf/annotation/types"
      autoload :Highlight, "eikogram/pdf/annotation/types"
      autoload :Underline, "eikogram/pdf/annotation/types"
      autoload :Squiggly, "eikogram/pdf/annotation/types"
      autoload :StrikeOut, "eikogram/pdf/annotation/types"
      autoload :Square, "eikogram/pdf/annotation/types"
      autoload :Circle, "eikogram/pdf/annotation/types"
      autoload :Line, "eikogram/pdf/annotation/types"
      autoload :Polygon, "eikogram/pdf/annotation/types"
      autoload :Polyline, "eikogram/pdf/annotation/types"
      autoload :Ink, "eikogram/pdf/annotation/types"
      autoload :Widget, "eikogram/pdf/annotation/types"
      autoload :Caret, "eikogram/pdf/annotation/types"
      autoload :Redact, "eikogram/pdf/annotation/types"
      autoload :Watermark, "eikogram/pdf/annotation/types"
      autoload :PrinterMark, "eikogram/pdf/annotation/types"
      autoload :Screen, "eikogram/pdf/annotation/types"
      autoload :Sound, "eikogram/pdf/annotation/types"

      # The subtype registry is CONTEXT: a per-Ractor table seeded from the
      # published global read-only table (a class-level ivar raises
      # Ractor::IsolationError in a worker Ractor).
      REGISTRY_KEY = :annotations
      private_constant :REGISTRY_KEY

      class << self
        def create(subtype, document:, page:, **opts)
          ensure_loaded
          klass = registry[subtype]
          return build_fallback(subtype, document, page, opts) unless klass

          klass.create(document: document, page: page, **opts)
        end

        def registry
          Eikogram::Pdf.context.registry(REGISTRY_KEY)
        end

        def register(subtype, klass)
          Eikogram::Pdf.context.register(REGISTRY_KEY, subtype, klass)
        end

        def [](subtype)
          ensure_loaded
          registry[subtype]
        end

        def subtypes
          ensure_loaded
          registry.keys
        end

        private

        def ensure_loaded
          return if Eikogram::Pdf.context.loaded?(REGISTRY_KEY)

          # Trigger the types.rb load which registers all subtypes.
          Eikogram::Pdf::Annotation::Text
          Eikogram::Pdf.context.mark_loaded(REGISTRY_KEY)
        end

        def build_fallback(subtype, document, page, opts)
          Base.create(subtype, document: document, page: page, **opts)
        end
      end
    end
  end
end
