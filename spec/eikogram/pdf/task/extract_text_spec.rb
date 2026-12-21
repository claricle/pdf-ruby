# frozen_string_literal: true

require "spec_helper"
require "stringio"

RSpec.describe Eikogram::Pdf::Task::ExtractText do
  it "keeps text before malformed trailing content in strict mode" do
    doc = Eikogram::Pdf::Document.new(config: { "source.recover_malformed" => false })
    page = doc.pages.add
    stream = doc.add({}, type: Eikogram::Pdf::Model::Cos::Stream)
    stream.stream = "BT (Hello) Tj ET [ 1 2"
    page[:Contents] = stream.ref

    expect(described_class.call(doc)).to eq(["Hello"])
    expect(described_class.call_single_page(page)).to eq("Hello")
  end

  it "extracts text from a eikogram-pdf-generated document" do
    doc = Eikogram::Pdf::Document.new
    font = doc.fonts.add("Helvetica")
    doc.pages.add.canvas.text("Hello, World!", at: [72, 720], font: font, size: 12)
    text = described_class.call(doc).first
    expect(text).to include("Hello")
    expect(text).to include("World")
  end

  it "extracts text from a multi-page document" do
    doc = Eikogram::Pdf::Document.new
    font = doc.fonts.add("Helvetica")
    3.times do |i|
      page = doc.pages.add
      page.canvas.text("Page #{i + 1} content here", at: [72, 720], font: font, size: 12)
    end
    texts = described_class.call(doc)
    expect(texts.length).to eq(3)
    expect(texts[0]).to include("Page 1")
    expect(texts[1]).to include("Page 2")
    expect(texts[2]).to include("Page 3")
  end

  it "handles documents without content gracefully" do
    doc = Eikogram::Pdf::Document.new
    doc.pages.add # empty page
    texts = described_class.call(doc)
    expect(texts.first).to eq("")
  end

  it "yields pages when block given" do
    doc = Eikogram::Pdf::Document.new
    font = doc.fonts.add("Helvetica")
    doc.pages.add.canvas.text("Hi", at: [72, 720], font: font, size: 12)
    pages_yielded = []
    described_class.call(doc) { |page, _text| pages_yielded << page }
    expect(pages_yielded.length).to eq(1)
  end

  it "uses the document nesting limit for document and single-page extraction" do
    doc = Eikogram::Pdf::Document.new(config: { "parser.max_nesting_depth" => 1000 })
    page = doc.pages.add
    stream = doc.add({}, type: Eikogram::Pdf::Model::Cos::Stream)
    stream.stream = "/Span << /Data #{'[' * 150}#{']' * 150} >> BDC BT (Hello) Tj ET EMC"
    page[:Contents] = stream.ref

    expect(described_class.call(doc)).to eq(["Hello"])
    expect(described_class.call_single_page(page)).to eq("Hello")
  end
end
