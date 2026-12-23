# frozen_string_literal: true

module Eikogram
  module Pdf
    # Font loader registry. Extends the 14-standard-font loader in
    # +Document::Fonts+ with TrueType and Type1 font file loaders.
    module FontLoader
      autoload :TrueType, "eikogram/pdf/font_loader/true_type"
      autoload :Type1, "eikogram/pdf/font_loader/type1"
      autoload :Standard14, "eikogram/pdf/font_loader/standard14"
      autoload :FromFile, "eikogram/pdf/font_loader/from_file"
      autoload :VariantFromName, "eikogram/pdf/font_loader/variant_from_name"
      autoload :FromConfiguration, "eikogram/pdf/font_loader/from_configuration"
      autoload :Type3, "eikogram/pdf/font_loader/type3"
    end
  end
end
