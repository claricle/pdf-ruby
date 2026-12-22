# frozen_string_literal: true

module Eikogram
  module Pdf
    # Layout engine (mirrors HexaPDF::Layout). High-level document
    # composition: Frame + Box + Composer. Boxes (text, image, table,
    # list) are placed into Frames which represent page regions. Content
    # flows across pages when a Frame fills up.
    module Layout
      autoload :Frame, "eikogram/pdf/layout/frame"
      autoload :Style, "eikogram/pdf/layout/style"
      autoload :NumericRefinements, "eikogram/pdf/layout/numeric_refinements"
      autoload :Box, "eikogram/pdf/layout/box"
      autoload :ContainerBox, "eikogram/pdf/layout/container_box"
      autoload :TextBox, "eikogram/pdf/layout/text_box"
      autoload :ImageBox, "eikogram/pdf/layout/image_box"
      autoload :ListBox, "eikogram/pdf/layout/list_box"
      autoload :TableBox, "eikogram/pdf/layout/table_box"
      autoload :MultiPageTableBox, "eikogram/pdf/layout/multi_page_table_box"
      autoload :ColumnBox, "eikogram/pdf/layout/column_box"
      autoload :InlineBox, "eikogram/pdf/layout/inline_box"
      autoload :BoxFitter, "eikogram/pdf/layout/box_fitter"
      autoload :PageStyle, "eikogram/pdf/layout/page_style"
      autoload :TextLayouter, "eikogram/pdf/layout/text_layouter"
      autoload :TextFragment, "eikogram/pdf/layout/text_fragment"
      autoload :Line, "eikogram/pdf/layout/line"
      autoload :Bidi, "eikogram/pdf/layout/bidi"
      autoload :Hyphenation, "eikogram/pdf/layout/hyphenation"
      autoload :TextShaper, "eikogram/pdf/layout/text_shaper"
      autoload :PolygonFrame, "eikogram/pdf/layout/polygon_frame"
      autoload :FontFallback, "eikogram/pdf/layout/font_fallback"
      autoload :JustificationKashidas, "eikogram/pdf/layout/justification_kashidas"
      autoload :MultiCellTextLayout, "eikogram/pdf/layout/multi_cell_text_layout"
      autoload :RomanNumeral, "eikogram/pdf/layout/list_box"
    end
  end
end
