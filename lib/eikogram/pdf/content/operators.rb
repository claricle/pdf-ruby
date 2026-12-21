# frozen_string_literal: true

module Eikogram
  module Pdf
    module Content
      # Operator implementation files. Each file defines one or more
      # Operator::Base subclasses that register themselves on load.
      # Eager loading is triggered by Operator.eager_load!.
      module Operators
        autoload :General, "eikogram/pdf/content/operators/general"
        autoload :Path, "eikogram/pdf/content/operators/path"
        autoload :Painting, "eikogram/pdf/content/operators/painting"
        autoload :TextState, "eikogram/pdf/content/operators/text_state"
        autoload :TextPositioning, "eikogram/pdf/content/operators/text_positioning"
        autoload :TextShowing, "eikogram/pdf/content/operators/text_showing"
        autoload :Color, "eikogram/pdf/content/operators/color"
        autoload :GraphicsStateParams, "eikogram/pdf/content/operators/graphics_state_params"
        autoload :MarkedContent, "eikogram/pdf/content/operators/marked_content"
        autoload :Shading, "eikogram/pdf/content/operators/shading"
        autoload :Compatibility, "eikogram/pdf/content/operators/compatibility"
        autoload :Type3, "eikogram/pdf/content/operators/type3"
        autoload :Clipping, "eikogram/pdf/content/operators/clipping"
      end
    end
  end
end
