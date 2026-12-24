# frozen_string_literal: true

require "spec_helper"
require "open3"

RSpec.describe Eikogram::Pdf do
  it "exposes a version string" do
    expect(Eikogram::Pdf::VERSION).to match(/\A\d+\.\d+\.\d+/)
  end

  it "loads lazily without raising on the autoload tree" do
    expect { Eikogram::Pdf::VERSION }.not_to raise_error
    expect { Eikogram::Pdf::PdfConstants::HEADER_PREFIX }.not_to raise_error
  end

  it "autoloads every error class defined in error.rb from the top-level namespace" do
    error_rb = File.expand_path("../../../lib/eikogram/pdf/error.rb", __dir__)
    names = File.read(error_rb).scan(/^    class (\w+)/).flatten
    script = "require 'eikogram/pdf'; " \
             "print #{names.inspect}.reject { |n| Eikogram::Pdf.autoload?(n.to_sym) }.join(',')"
    lib = File.expand_path("../../../lib", __dir__)
    out, status = Open3.capture2(RbConfig.ruby, "-I", lib, "-e", script)

    expect(status.success?).to be(true)
    expect(names).to include("FormRecursionError")
    expect(out).to eq("")
  end
end

RSpec.describe Eikogram::Pdf::Error do
  it "is the root of the error hierarchy" do
    expect(Eikogram::Pdf::ParseError < Eikogram::Pdf::Error).to be(true)
    expect(Eikogram::Pdf::LexError < Eikogram::Pdf::ParseError).to be(true)
    expect(Eikogram::Pdf::SyntaxError < Eikogram::Pdf::ParseError).to be(true)
    expect(Eikogram::Pdf::MalformedPdfError < Eikogram::Pdf::ParseError).to be(true)
    expect(Eikogram::Pdf::SerializeError < Eikogram::Pdf::Error).to be(true)
    expect(Eikogram::Pdf::FilterError < Eikogram::Pdf::Error).to be(true)
    expect(Eikogram::Pdf::EncryptionError < Eikogram::Pdf::Error).to be(true)
    expect(Eikogram::Pdf::UnsupportedVersionError < Eikogram::Pdf::Error).to be(true)
    expect(Eikogram::Pdf::ObjectReferenceError < Eikogram::Pdf::Error).to be(true)
    expect(Eikogram::Pdf::ValidationError < Eikogram::Pdf::Error).to be(true)
  end

  describe Eikogram::Pdf::ParseError do
    it "carries a source position" do
      err = Eikogram::Pdf::ParseError.new("oops", source_position: [12, 5])
      expect(err.source_position).to eq([12, 5])
      expect(err.message).to eq("oops")
    end
  end

  describe Eikogram::Pdf::MalformedPdfError do
    it "reports whether recovery succeeded" do
      recovered = Eikogram::Pdf::MalformedPdfError.new("fixed", recovered: true)
      unrecovered = Eikogram::Pdf::MalformedPdfError.new("broken", recovered: false)
      expect(recovered).to be_recovered
      expect(unrecovered).not_to be_recovered
    end
  end

  describe Eikogram::Pdf::FilterError do
    it "carries the failing filter name" do
      err = Eikogram::Pdf::FilterError.new("bad zlib", filter_name: "FlateDecode")
      expect(err.filter_name).to eq("FlateDecode")
    end
  end

  describe Eikogram::Pdf::UnsupportedVersionError do
    it "carries the unsupported version" do
      err = Eikogram::Pdf::UnsupportedVersionError.new("nope", version: "9.9")
      expect(err.version).to eq("9.9")
    end
  end

  describe Eikogram::Pdf::ObjectReferenceError do
    it "carries oid and gen" do
      err = Eikogram::Pdf::ObjectReferenceError.new("dangling", oid: 17, gen: 0)
      expect(err.oid).to eq(17)
      expect(err.gen).to eq(0)
    end
  end

  describe Eikogram::Pdf::ValidationError do
    it "carries the field name and predicate name" do
      err = Eikogram::Pdf::ValidationError.new("bad", field_name: "Rotate",
                                             predicate_name: "fn:Eval")
      expect(err.field_name).to eq("Rotate")
      expect(err.predicate_name).to eq("fn:Eval")
    end
  end
end

RSpec.describe Eikogram::Pdf::PdfConstants do
  it "declares the PDF header magic" do
    expect(Eikogram::Pdf::PdfConstants::HEADER_PREFIX).to eq("%PDF-")
  end

  it "lists versions oldest to newest, ending at 2.0" do
    expect(Eikogram::Pdf::PdfConstants::PDF_VERSIONS.last).to eq("2.0")
    expect(Eikogram::Pdf::PdfConstants::PDF_VERSIONS).to eq(
      %w[1.0 1.1 1.2 1.3 1.4 1.5 1.6 1.7 2.0]
    )
  end

  it "recognises the structural keywords" do
    keywords = Eikogram::Pdf::PdfConstants::KEYWORDS
    %w[obj endobj stream endstream xref startxref trailer true false null].each do |kw|
      expect(keywords).to include(kw)
    end
  end
end

RSpec.describe Eikogram::Pdf::Configuration do
  it "deep-merges user overrides into the defaults" do
    config = Eikogram::Pdf::Configuration.new("source.recover_malformed" => false)
    expect(config["source.recover_malformed"]).to be(false)
    expect(config["document.auto_decrypt"]).to be(true)
  end

  it "is frozen" do
    expect(Eikogram::Pdf::Configuration.new).to be_frozen
  end
end
