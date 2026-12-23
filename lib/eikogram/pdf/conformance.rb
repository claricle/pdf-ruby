# frozen_string_literal: true

module Eikogram
  module Pdf
    module Conformance
      autoload :Rule, "eikogram/pdf/conformance/rule"
      autoload :RuleSet, "eikogram/pdf/conformance/rule"
      autoload :Violation, "eikogram/pdf/conformance/rule"
      autoload :ValidationResult, "eikogram/pdf/conformance/rule"
      autoload :PdfA, "eikogram/pdf/conformance/pdf_a"
      autoload :PdfA4Deep, "eikogram/pdf/conformance/pdf_a4_deep"
      autoload :PdfUA, "eikogram/pdf/conformance/pdf_ua"
      autoload :PdfUA2Deep, "eikogram/pdf/conformance/pdf_ua2_deep"
      autoload :PdfUATaggingDeep, "eikogram/pdf/conformance/pdf_ua_tagging_deep"
      autoload :PdfX, "eikogram/pdf/conformance/pdf_x"
      autoload :PdfVT, "eikogram/pdf/conformance/pdf_vt"
      autoload :Pdf2AF, "eikogram/pdf/conformance/pdf_2_af"
      autoload :Pades, "eikogram/pdf/conformance/pades"
      autoload :Ltv, "eikogram/pdf/conformance/ltv"
      autoload :TaggedPdf, "eikogram/pdf/conformance/tagged_pdf"
      autoload :StructureElements, "eikogram/pdf/conformance/structure_elements"
      autoload :VeraPdfBridge, "eikogram/pdf/conformance/verapdf_bridge"
    end
  end
end
