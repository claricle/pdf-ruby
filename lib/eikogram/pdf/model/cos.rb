# frozen_string_literal: true

module Eikogram
  module Pdf
    module Model
      # COS value layer: literal PDF types and the Dictionary field system
      # that drives semantic Type subclasses.
      #
      # Scalars use native Ruby types wherever possible (no wrapper classes):
      #   true/false, Integer, Float, Symbol (Name), String, nil (Null).
      # Helpers for Name encode/decode and String text/binary conversion
      # live in Cos::NameEncoding and Cos::StringEncoding.
      module Cos
        autoload :Fields, "eikogram/pdf/model/cos/fields"
        autoload :NameEncoding, "eikogram/pdf/model/cos/name_encoding"
        autoload :StringEncoding, "eikogram/pdf/model/cos/string_encoding"
        autoload :Dictionary, "eikogram/pdf/model/cos/dictionary"
        autoload :Stream, "eikogram/pdf/model/cos/stream"
        autoload :ArlingtonBacked, "eikogram/pdf/model/cos/arlington_backed"
        autoload :TextString, "eikogram/pdf/model/cos/text_string"
      end
    end
  end
end
