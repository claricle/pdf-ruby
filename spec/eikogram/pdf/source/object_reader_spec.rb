# frozen_string_literal: true

require "spec_helper"
require "stringio"

RSpec.describe Eikogram::Pdf::Source::ObjectReader do
  context "with a shifted catalog xref offset" do
    let(:original) { Eikogram::Pdf::Document.new.tap { |doc| doc.pages.add } }
    let(:oid) { original.catalog.oid }
    let(:source) do
      io = StringIO.new("".b)
      original.write(io: io)
      io.string.sub(/^#{catalog_row(io.string)}/, catalog_row(io.string, shift: 2))
    end

    def catalog_row(bytes, shift: 0)
      format("%010d 00000 n", bytes.index("#{oid} 0 obj\n") + shift)
    end

    it "rejects the shifted offset in strict mode and locates the xref row" do
      document = Eikogram::Pdf.parse(source, config: { "source.recover_malformed" => false })
      row = catalog_row(source, shift: 2)

      expect { document.catalog }.to raise_error(Eikogram::Pdf::ParseError, /invalid xref offset .* for object #{oid} 0/) do |error|
        expect(error.source_position).to eq(source.index(row))
      end
    end

    it "recovers the catalog by default" do
      expect(Eikogram::Pdf.parse(source).catalog.oid).to eq(oid)
    end
  end

  describe "an oversized stream length beside a self-referencing length" do
    let(:content) { "BT /F1 12 Tf 10 10 Td (Hi) Tj ET" }
    let(:source) do
      objects = [
        "<< /Type /Catalog /Pages 2 0 R >>",
        "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
        "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 100 100] " \
        "/Resources << /Font << /F1 5 0 R >> >> /Contents 4 0 R >>",
        "<< /Length 999999999999 >>\nstream\n#{content}\nendstream",
        "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
        "<< /Length 6 0 R >>\nstream\nabc\nendstream",
      ]
      pdf = +"%PDF-1.7\n"
      offsets = objects.each_with_index.map do |body, index|
        offset = pdf.bytesize
        pdf << "#{index + 1} 0 obj\n#{body}\nendobj\n"
        offset
      end
      xref_offset = pdf.bytesize
      pdf << "xref\n0 7\n0000000000 65535 f \n"
      offsets.each { |offset| pdf << format("%010d 00000 n \n", offset) }
      pdf << "trailer\n<< /Size 7 /Root 1 0 R >>\nstartxref\n#{xref_offset}\n%%EOF\n"
    end
    let(:document) do
      Eikogram::Pdf::Document.new(io: StringIO.new(source),
                                  config: { "source.recover_malformed" => recover })
    end
    let(:recover) { false }

    def expect_length_error(&block)
      expect(&block)
        .to raise_error(Eikogram::Pdf::SyntaxError, "declared stream length exceeds remaining source bytes") { |error|
          expect(error.source_position).to eq(source.index(content))
        }
    end

    it "preserves the positioned syntax error when resolving page contents in strict mode" do
      expect_length_error { document.pages.first[:Contents] }
    end

    it "preserves the positioned syntax error when decoding page contents in strict mode" do
      expect_length_error { document.pages.first.decoded_content }
    end

    it "preserves the positioned syntax error when extracting text in strict mode" do
      expect_length_error { Eikogram::Pdf::Task::ExtractText.call(document) }
    end

    it "preserves the positioned syntax error when extracting a single page in strict mode" do
      expect_length_error { Eikogram::Pdf::Task::ExtractText.call_single_page(document.pages.first) }
    end

    context "with recovery enabled" do
      let(:recover) { true }

      it "decodes the oversized stream without resolving the neighbouring object" do
        expect(document.pages.first.decoded_content).to eq(content)
      end

      it "extracts the stream's text" do
        expect(Eikogram::Pdf::Task::ExtractText.call(document)).to eq(["Hi"])
        expect(Eikogram::Pdf::Task::ExtractText.call_single_page(document.pages.first)).to eq("Hi")
      end
    end
  end
end
