# frozen_string_literal: true

module Eikogram
  module Pdf
    # Reading layer: PDF bytes -> Tokenizer -> Parser -> COS object
    # graph -> ObjectReader resolves References via xref -> Document.
    #
    # Same layering concept as `postscript/source/`: a byte-level
    # state-machine Tokenizer feeds a recursive-descent Parser that
    # emits Model values. References are stored as +Model::Reference+
    # values and resolved lazily via the owning Document's ObjectReader.
    module Source
      autoload :Token, "eikogram/pdf/source/token"
      autoload :Tokenizer, "eikogram/pdf/source/tokenizer"
      autoload :Parser, "eikogram/pdf/source/parser"
      autoload :HeaderReader, "eikogram/pdf/source/header_reader"
      autoload :TrailerReader, "eikogram/pdf/source/trailer_reader"
      autoload :XrefTableReader, "eikogram/pdf/source/xref_table_reader"
      autoload :XrefStreamReader, "eikogram/pdf/source/xref_stream_reader"
      autoload :ObjectReader, "eikogram/pdf/source/object_reader"
      autoload :ObjectStreamReader, "eikogram/pdf/source/object_stream_reader"
      autoload :Recovery, "eikogram/pdf/source/recovery"
      autoload :LinearizationDetection, "eikogram/pdf/source/linearization_detection"
      autoload :LinearizationReader, "eikogram/pdf/source/linearization_reader"
    end
  end
end
