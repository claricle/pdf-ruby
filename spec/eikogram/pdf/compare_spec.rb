# frozen_string_literal: true

require "spec_helper"
require "stringio"

RSpec.describe Eikogram::Pdf::Compare do
  let(:doc_a) do
    Eikogram::Pdf::Document.new.tap do |doc|
      font = doc.fonts.add("Helvetica")
      doc.pages.add.canvas.text("Hello, World!", at: [72, 720], font: font, size: 12)
    end
  end

  let(:doc_a_copy) do
    Eikogram::Pdf::Document.new.tap do |doc|
      font = doc.fonts.add("Helvetica")
      doc.pages.add.canvas.text("Hello, World!", at: [72, 720], font: font, size: 12)
    end
  end

  let(:doc_b) do
    Eikogram::Pdf::Document.new.tap do |doc|
      font = doc.fonts.add("Helvetica")
      doc.pages.add.canvas.text("Goodbye, World!", at: [72, 720], font: font, size: 12)
    end
  end

  describe ".compare" do
    it "returns a Report" do
      report = described_class.compare(doc_a, doc_a_copy)
      expect(report).to be_a(Eikogram::Pdf::Compare::Report)
    end

    it "reports equivalence for identical docs" do
      report = described_class.compare(doc_a, doc_a_copy)
      expect(report.equivalent?).to be true
    end

    it "detects text differences" do
      report = described_class.compare(doc_a, doc_b)
      expect(report.equivalent?).to be false
      expect(report.per_page_text_diffs).not_to be_empty
    end

    it "reports page count delta" do
      doc_two_pages = Eikogram::Pdf::Document.new.tap do |doc|
        doc.pages.add
        doc.pages.add
      end
      doc_one_page = Eikogram::Pdf::Document.new.tap { |d| d.pages.add }

      report = described_class.compare(doc_one_page, doc_two_pages)
      expect(report.page_count_delta).to eq(1)
    end
  end

  describe "font comparison" do
    def font_resource(doc, name, program)
      font = doc.add({ Type: :Font, Subtype: :Type1, BaseFont: name })
      if program
        stream = doc.add({ Subtype: :Type1C }, type: Eikogram::Pdf::Model::Cos::Stream)
        stream.stream = "font program bytes"
        key = program == :cff ? :FontFile3 : :FontFile2
        font[:FontDescriptor] = doc.add({ Type: :FontDescriptor, key => stream.ref }).ref
      end
      font.ref
    end

    def font_pdf(name, program: nil, programs: [program])
      doc = Eikogram::Pdf::Document.new
      fonts = programs.each_with_index.to_h do |kind, index|
        [:"F#{index}", font_resource(doc, name, kind)]
      end
      doc.pages.add[:Resources] = { Font: fonts }
      # Unused indirect fonts must not appear in the resource inventory.
      doc.add({ Type: :Font, Subtype: :Type1, BaseFont: :Unused })
      io = StringIO.new
      doc.write(io: io)
      io.string
    end

    it "reports embedding lost from one of two fonts with the same name" do
      left = font_pdf(:Dup, programs: [:cff, nil])
      right = font_pdf(:Dup, programs: [nil, nil])
      report = described_class.compare(left, right)

      expect(report.font_diff[:changed]).to eq([
                                                 { font: "Dup", left: { embedded: true, program: :cff },
                                                   right: { embedded: false, program: nil } },
                                               ])
      expect(report.equivalent?).to be false
      expect(report.summary).to include("font_changes=1")
    end

    it "ignores resource order for fonts with the same name" do
      left = font_pdf(:Dup, programs: [:cff, nil])
      right = font_pdf(:Dup, programs: [nil, :cff])
      report = described_class.compare(left, right)

      expect(report.font_diff).to eq(added: [], removed: [], common: ["Dup"], changed: [])
      expect(report.equivalent?).to be true
    end

    it "counts an unpaired same-name font as removed or added" do
      both = font_pdf(:Dup, programs: [:cff, nil])
      single = font_pdf(:Dup)

      expect(described_class.compare(both, single).font_diff).to eq(
        added: [], removed: ["Dup"], common: ["Dup"], changed: []
      )
      expect(described_class.compare(single, both).font_diff).to eq(
        added: ["Dup"], removed: [], common: ["Dup"], changed: []
      )
    end

    it "reports embedding lost for the same base font" do
      left = font_pdf(:"ABCDEF+Example", program: :cff)
      right = font_pdf(:Example)
      report = described_class.compare(left, right)

      expect(report.font_diff).to eq(
        added: [], removed: [], common: ["Example"],
        changed: [{ font: "Example",
                    left: { embedded: true, program: :cff },
                    right: { embedded: false, program: nil } }]
      )
      expect(report.equivalent?).to be false
      expect(report.summary).to include("DIFFERENT", "font_changes=1")
    end

    it "reports a font program change with embedding preserved" do
      left = font_pdf(:"ABCDEF+Example", program: :cff)
      right = font_pdf(:"GHIJKL+Example", program: :truetype)
      report = described_class.compare(left, right)

      expect(report.font_diff).to eq(
        added: [], removed: [], common: ["Example"],
        changed: [{ font: "Example",
                    left: { embedded: true, program: :cff },
                    right: { embedded: true, program: :truetype } }]
      )
      expect(report.equivalent?).to be false
      expect(report.summary).to include("DIFFERENT", "font_changes=1")
    end

    it "ignores subset tag changes when the font properties match" do
      left = font_pdf(:"ABCDEF+Example", program: :cff)
      right = font_pdf(:"GHIJKL+Example", program: :cff)
      report = described_class.compare(left, right)

      expect(report.font_diff).to eq(added: [], removed: [], common: ["Example"], changed: [])
      expect(report.equivalent?).to be true
      expect(report.summary).to include("font_changes=0")
    end

    it "reports added and removed base font names" do
      report = described_class.compare(font_pdf(:"ABCDEF+First"), font_pdf(:Second))

      expect(report.font_diff).to eq(added: ["Second"], removed: ["First"], common: [], changed: [])
      expect(report.equivalent?).to be false
      expect(report.summary).to include("font_changes=2")
    end
  end

  describe ".equivalent?" do
    it "returns true for identical docs" do
      expect(described_class.equivalent?(doc_a, doc_a_copy)).to be true
    end

    it "returns false for different docs" do
      expect(described_class.equivalent?(doc_a, doc_b)).to be false
    end
  end

  describe "accepts bytes" do
    it "compares from raw PDF bytes" do
      io_a = StringIO.new
      doc_a.write(io: io_a)
      io_b = StringIO.new
      doc_b.write(io: io_b)

      report = described_class.compare(io_a.string, io_b.string)
      expect(report.equivalent?).to be false
    end
  end

  describe "Report" do
    it "has a similarity score" do
      report = described_class.compare(doc_a, doc_b)
      expect(report.similarity).to be_a(Float)
      expect(report.similarity).to be > 0.0
      expect(report.similarity).to be <= 1.0
    end

    it "has a summary string" do
      report = described_class.compare(doc_a, doc_b)
      expect(report.summary).to include("DIFFERENT")
    end

    it "reports font differences" do
      doc_with_times = Eikogram::Pdf::Document.new.tap do |doc|
        font = doc.fonts.add("Times-Roman")
        doc.pages.add.canvas.text("Test", at: [72, 720], font: font, size: 12)
      end

      report = described_class.compare(doc_a, doc_with_times)
      added = report.font_diff[:added]
      removed = report.font_diff[:removed]
      expect(added + removed).not_to be_empty
    end

    it "detects metadata differences" do
      doc_a.metadata.title = "Document A"
      doc_b.metadata.title = "Document B"

      report = described_class.compare(doc_a, doc_b)
      expect(report.metadata_diff).not_to be_empty
    end

    it "serialises to hash" do
      report = described_class.compare(doc_a, doc_b)
      h = report.to_h
      expect(h).to include(:equivalent, :similarity, :page_count_delta)
    end
  end

  describe "outline comparison" do
    it "detects added bookmarks" do
      doc_without = Eikogram::Pdf::Document.new.tap { |d| d.pages.add }
      doc_with = Eikogram::Pdf::Document.new.tap do |doc|
        doc.pages.add
        doc.outline.add("Chapter 1")
        doc.outline.build!
      end

      report = described_class.compare(doc_without, doc_with)
      expect(report.outline_diff[:added]).to include("Chapter 1")
    end
  end
end
