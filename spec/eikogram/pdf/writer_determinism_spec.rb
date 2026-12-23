# frozen_string_literal: true

require "spec_helper"
require "tmpdir"

RSpec.describe "Writer determinism" do
  def build_document
    doc = Eikogram::Pdf::Document.new
    font = doc.fonts.add("Helvetica")
    2.times do |i|
      doc.pages.add.canvas.tap do |c|
        c.text("Page #{i}", at: [72, 720], font: font, size: 18)
        c.rectangle(point: [72, 700], width: 200, height: 50)
        c.stroke
      end
    end
    doc
  end

  def bytes_of(doc)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "out.pdf")
      doc.write(path)
      File.binread(path)
    end
  end

  it "writes byte-identical output for the same Canvas-built document" do
    first = bytes_of(build_document)
    second = bytes_of(build_document)
    expect(second).to eq(first)
  end

  it "writes the same bytes when one document is written twice" do
    doc = build_document
    first = bytes_of(doc)
    second = bytes_of(doc)
    expect(second).to eq(first)
  end

  it "parses and rewrites one fixture to identical bytes" do
    Dir.mktmpdir do |dir|
      fixture = File.join(dir, "fixture.pdf")
      build_document.write(fixture)

      first = bytes_of(Eikogram::Pdf.open(fixture))
      second = bytes_of(Eikogram::Pdf.open(fixture))
      expect(second).to eq(first)
    end
  end

  it "writes identical bytes when the Info dates are supplied explicitly" do
    time = Time.utc(2024, 1, 2, 3, 4, 5)
    docs = Array.new(2) do
      build_document.tap do |d|
        d.info.creation_date = time
        d.info.mod_date = time
      end
    end
    expect(bytes_of(docs[0])).to eq(bytes_of(docs[1]))
  end

  # Encryption file identifiers (Document::Encryption and
  # StandardSecurityHandler) are random unless the caller supplies an ID, so
  # encrypted output is intentionally not byte-identical across writes and is
  # not pinned here.
end
