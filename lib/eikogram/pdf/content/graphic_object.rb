# frozen_string_literal: true

module Eikogram
  module Pdf
    module Content
      # High-level shape primitives. Each is a small value object with
      # a +draw(canvas)+ method that emits the right path operators.
      # Adding a new shape = adding one class + (optionally) registering
      # it for the Canvas DSL.
      module GraphicObject
        autoload :Arc, "eikogram/pdf/content/graphic_object/arc"
        autoload :Polyline, "eikogram/pdf/content/graphic_object/polyline"
        autoload :Rectangle, "eikogram/pdf/content/graphic_object/rectangle"
        autoload :Curve, "eikogram/pdf/content/graphic_object/curve"
      end
    end
  end
end
