# frozen_string_literal: true

module Eikogram
  module Pdf
    autoload :VERSION, "eikogram/pdf/version"

    autoload :Error, "eikogram/pdf/error"
    autoload :ParseError, "eikogram/pdf/error"
    autoload :LexError, "eikogram/pdf/error"
    autoload :SyntaxError, "eikogram/pdf/error"
    autoload :MalformedPdfError, "eikogram/pdf/error"
    autoload :SerializeError, "eikogram/pdf/error"
    autoload :FilterError, "eikogram/pdf/error"
    autoload :EncryptionError, "eikogram/pdf/error"
    autoload :UnsupportedVersionError, "eikogram/pdf/error"
    autoload :ValidationError, "eikogram/pdf/error"
    autoload :ObjectReferenceError, "eikogram/pdf/error"

    autoload :Configuration, "eikogram/pdf/configuration"
    autoload :DataDir, "eikogram/pdf/data_dir"
    autoload :PdfConstants, "eikogram/pdf/pdf_constants"
    autoload :PdfVersion, "eikogram/pdf/pdf_version"

    autoload :Source, "eikogram/pdf/source"
    autoload :Model, "eikogram/pdf/model"
    autoload :Arlington, "eikogram/pdf/arlington"
    autoload :Filter, "eikogram/pdf/filter"
    autoload :Content, "eikogram/pdf/content"
    autoload :Encryption, "eikogram/pdf/encryption"
    autoload :DigitalSignature, "eikogram/pdf/digital_signature"

    autoload :Font, "eikogram/pdf/font"
    autoload :FontLoader, "eikogram/pdf/font_loader"
    autoload :FontResolver, "eikogram/pdf/font_resolver"
    autoload :ImageLoader, "eikogram/pdf/image_loader"
    autoload :Image, "eikogram/pdf/image"
    autoload :Task, "eikogram/pdf/task"
    autoload :Color, "eikogram/pdf/color"
    autoload :Annotation, "eikogram/pdf/annotation"
    autoload :Appearance, "eikogram/pdf/appearance"
    autoload :Conformance, "eikogram/pdf/conformance"
    autoload :Validator, "eikogram/pdf/validator"
    autoload :Lens, "eikogram/pdf/lens"
    autoload :XMP, "eikogram/pdf/xmp"
    autoload :Destination, "eikogram/pdf/destination"
    autoload :Linearization, "eikogram/pdf/linearization"
    autoload :Action, "eikogram/pdf/action"

    autoload :Serializer, "eikogram/pdf/serializer"
    autoload :Writer, "eikogram/pdf/writer"
    autoload :Importer, "eikogram/pdf/importer"
    autoload :XrefSection, "eikogram/pdf/xref_section"
    autoload :Document, "eikogram/pdf/document"

    autoload :Layout, "eikogram/pdf/layout"
    autoload :Composer, "eikogram/pdf/composer"
    autoload :Compare, "eikogram/pdf/compare"
    autoload :TestUtils, "eikogram/pdf/test_utils"
    autoload :CLI, "eikogram/pdf/cli"

    require "logger"
    require "stringio"

    class << self
      # Open a PDF file (path or block over the file handle).
      def open(path, **, &)
        Document.open(path, **, &)
      end

      # Parse PDF bytes/IO into a Document.
      def parse(io, **)
        io = StringIO.new(io.b) if io.is_a?(String)
        Document.new(io: io, **)
      end
    end

    def self.logger
      @logger ||= Logger.new($stderr, level: Logger::WARN)
    end

    def self.logger=(log)
      @logger = log
    end
  end
end
