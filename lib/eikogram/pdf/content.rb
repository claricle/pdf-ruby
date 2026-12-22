# frozen_string_literal: true

module Eikogram
  module Pdf
    module Content
      autoload :GraphicsState, "eikogram/pdf/content/graphics_state"
      autoload :Operator, "eikogram/pdf/content/operator"
      autoload :Parser, "eikogram/pdf/content/parser"
      autoload :InlineImage, "eikogram/pdf/content/inline_image"
      autoload :Processor, "eikogram/pdf/content/processor"
      autoload :ColorSpace, "eikogram/pdf/content/color_space"
      autoload :TransformationMatrix, "eikogram/pdf/content/transformation_matrix"
      autoload :Canvas, "eikogram/pdf/content/canvas"
      autoload :GraphicObject, "eikogram/pdf/content/graphic_object"
      autoload :Operators, "eikogram/pdf/content/operators"
      autoload :TilingPattern, "eikogram/pdf/content/tiling_pattern"
      autoload :HiddenTextDetector, "eikogram/pdf/content/hidden_text_detector"
      autoload :SmartTextExtractor, "eikogram/pdf/content/smart_text_extractor"
      autoload :Shading, "eikogram/pdf/content/shading"
    end
  end
end
