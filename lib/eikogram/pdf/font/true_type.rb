# frozen_string_literal: true

module Eikogram
  module Pdf
    module Font
      module TrueType
        autoload :File, "eikogram/pdf/font/true_type/file"
        autoload :Head, "eikogram/pdf/font/true_type/head"
        autoload :Hhea, "eikogram/pdf/font/true_type/hhea"
        autoload :Hmtx, "eikogram/pdf/font/true_type/hmtx"
        autoload :Cmap, "eikogram/pdf/font/true_type/cmap"
        autoload :OS2, "eikogram/pdf/font/true_type/os2"
        autoload :Maxp, "eikogram/pdf/font/true_type/maxp"
        autoload :Post, "eikogram/pdf/font/true_type/post"
        autoload :Name, "eikogram/pdf/font/true_type/name"
        autoload :Loca, "eikogram/pdf/font/true_type/loca"
        autoload :Glyf, "eikogram/pdf/font/true_type/glyf"
        autoload :Kern, "eikogram/pdf/font/true_type/kern"
        autoload :Wrapper, "eikogram/pdf/font/true_type/wrapper"
        autoload :Subsetter, "eikogram/pdf/font/true_type/subsetter"
      end
    end
  end
end
