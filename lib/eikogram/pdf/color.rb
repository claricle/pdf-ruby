# frozen_string_literal: true

module Eikogram
  module Pdf
    # Color spaces and color management. Provides domain types for
    # device color spaces (DeviceGray/RGB/CMYK), CIE-based spaces
    # (CalGray, CalRGB, Lab, ICCBased), and special spaces (Indexed,
    # Separation, DeviceN, Pattern).
    module Color
      autoload :ICCProfile, "eikogram/pdf/color/icc_profile"
      autoload :ColorSpace, "eikogram/pdf/color/color_space"
      autoload :DefaultProfile, "eikogram/pdf/color/default_profile"
      autoload :ICCValidator, "eikogram/pdf/color/icc_validator"
    end
  end
end
