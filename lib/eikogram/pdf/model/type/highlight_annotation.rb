# frozen_string_literal: true

module Eikogram
  module Pdf
    module Model
      module Type
        # Highlight annotation. /Subtype /Highlight.
        class HighlightAnnotation < TextMarkupAnnotation
          arlington_object "AnnotHighlight"
        end
      end
    end
  end
end
