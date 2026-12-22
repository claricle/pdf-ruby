# frozen_string_literal: true

module Eikogram
  module Pdf
    module Font
      # CFF (Compact Font Format, ISO 32000-2 Annex / Adobe CFF spec
      # TN5176) parsing and safe subsetting for OTF fonts embedded via
      # /FontFile3 /Subtype /OpenType.
      #
      # Layout: header, Name INDEX, Top DICT INDEX, String INDEX,
      # Global Subr INDEX, then (at offsets recorded in the Top DICT)
      # charset, CharStrings INDEX, Private DICT (+ Local Subr INDEX).
      module CFF
        autoload :Index, "eikogram/pdf/font/cff/index"
        autoload :Dict, "eikogram/pdf/font/cff/dict"
        autoload :File, "eikogram/pdf/font/cff/file"
        autoload :Subsetter, "eikogram/pdf/font/cff/subsetter"
      end
    end
  end
end
