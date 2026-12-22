# frozen_string_literal: true

module Eikogram
  module Pdf
    # Eikogram::Pdf domain model. Two layers:
    #
    # * COS (Common Object Syntax) — the literal PDF value types:
    #   Boolean, Integer, Real, String, Name, Null, Array, Dictionary,
    #   Stream, Reference. Lives under Model::Cos.
    #
    # * Type — semantic PDF object types (Catalog, Page, Font, ...).
    #   Each is a Dictionary subclass whose field metadata is sourced
    #   from the vendored Arlington TSVs. Lives under Model::Type.
    #
    # Both directions flow through Model:
    #   "PDF file <=> Model"     parse/serialize target
    #   "API Builder => Model"   Document/Canvas/Composer build into Model
    module Model
      autoload :Object, "eikogram/pdf/model/object"
      autoload :Reference, "eikogram/pdf/model/reference"
      autoload :PdfArray, "eikogram/pdf/model/pdf_array"
      autoload :Rectangle, "eikogram/pdf/model/rectangle"
      autoload :Matrix, "eikogram/pdf/model/matrix"
      autoload :Date, "eikogram/pdf/model/date"
      autoload :Cos, "eikogram/pdf/model/cos"
      autoload :Type, "eikogram/pdf/model/type"
    end
  end
end
