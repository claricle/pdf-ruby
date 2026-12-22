# frozen_string_literal: true

module Eikogram
  module Pdf
    # Font machinery: encoding tables, CMap parser, TrueType file parser,
    # AFM metrics, font loaders. Consumed by +Document::Fonts+.
    module Font
      autoload :Encoding, "eikogram/pdf/font/encoding"
      autoload :GlyphList, "eikogram/pdf/font/glyph_list"
      autoload :AFMParser, "eikogram/pdf/font/afm_parser"
      autoload :CMap, "eikogram/pdf/font/cmap"
      autoload :TrueType, "eikogram/pdf/font/true_type"
      autoload :CFF, "eikogram/pdf/font/cff"
      autoload :Sfnt, "eikogram/pdf/font/sfnt"
      autoload :Type1, "eikogram/pdf/font/type1"
      autoload :Metrics, "eikogram/pdf/font/metrics_helper"
      autoload :MetricsHelper, "eikogram/pdf/font/metrics_helper"
    end

    # Top-level font loader registry. Extends what +Document::Fonts+
    # already supports by adding TrueType and Type1 loaders.
    autoload :FontLoader, "eikogram/pdf/font_loader"
  end
end
