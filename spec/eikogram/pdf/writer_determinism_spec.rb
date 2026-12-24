# frozen_string_literal: true

require "spec_helper"
require "stringio"

# Identical input must give byte-identical output: writing the same
# logical Document twice (two freshly built Document instances) may not
# depend on hash order, object identity or the clock.
#
# Encryption is deliberately excluded: the standard security handler
# draws random salts / file keys per write, so encrypted output is
# intentionally non-deterministic.
RSpec.describe "Writer determinism" do
  let(:png_path) { File.expand_path("../../fixtures/images/test.png", __dir__) }

  def ttf_data
    head = "\x00".b * 54
    head[18, 2] = [1000].pack("n")
    hhea = "\x00".b * 36
    hhea[34, 2] = [3].pack("n")
    map = Array.new(256, 0)
    map[0x48] = 1
    cmap = [0, 1, 3, 1, 12].pack("n4N") + [0, 262, 0].pack("n3") + map.pack("C256")
    Eikogram::Pdf::Font::Sfnt.rebuild(
      "\x00\x01\x00\x00".b,
      "head" => head, "hhea" => hhea,
      "maxp" => [0x00010000, 3].pack("Nn") + ("\x00".b * 26),
      "hmtx" => [500, 0, 500, 0, 500, 0].pack("n6"),
      "loca" => [0, 6, 12, 18].pack("n4"),
      "glyf" => "\x00".b * 36, "cmap" => cmap
    )
  end

  def build_document
    doc = Eikogram::Pdf::Document.new
    page = doc.pages.add
    font = doc.fonts.add(StringIO.new(ttf_data))
    image = doc.images.add(png_path)
    form = doc.create_form_xobject(name: "Stamp", bbox: [0, 0, 50, 50])
    form.canvas.text("H", at: [5, 5], font: font, size: 12)
    form.finalize!
    form.register_on_page(page)

    canvas = page.canvas
    canvas.text("HH H", at: [72, 720], font: font, size: 24)
    canvas.draw_image(image, at: [72, 600], width: 40, height: 40)
    # Canvas#draw_image emits `q cm /Name Do Q`, which paints any
    # XObject by resource name, Form XObjects included.
    canvas.draw_image(form.name, at: [200, 600], width: 50, height: 50)
    doc
  end

  def write(doc)
    io = StringIO.new("".b)
    doc.write(io: io)
    io.string
  end

  def write_optimized(doc)
    io = StringIO.new("".b)
    Eikogram::Pdf::Task::Optimize.call(doc, io: io)
    io.string
  end

  it "writes a plain document identically twice" do
    first = write(build_document)
    second = write(build_document)
    expect(second).to eq(first)
  end

  it "writes the same Document object identically twice" do
    doc = build_document
    first = write(doc)
    second = write(doc)
    expect(second).to eq(first)
  end

  it "writes identically with stream compression" do
    bytes = Array.new(2) do
      doc = build_document
      doc.config["writer.compress_streams"] = true
      write(doc)
    end
    expect(bytes[0]).to eq(bytes[1])
  end

  it "writes identically with xref streams and object streams" do
    bytes = Array.new(2) do
      doc = build_document
      doc.config["writer.compress_streams"] = true
      doc.config["writer.use_xref_stream"] = true
      doc.config["writer.pack_object_streams"] = true
      write(doc)
    end
    expect(bytes[0]).to eq(bytes[1])
  end

  it "writes identically through Task::Optimize" do
    first = write_optimized(build_document)
    second = write_optimized(build_document)
    expect(second).to eq(first)
  end

  it "subsets the font in the output being compared" do
    parsed = Eikogram::Pdf.parse(write(build_document))
    subset = parsed.each_indirect_object.find do |o|
      o.is_a?(Eikogram::Pdf::Model::Cos::Stream) && o.value[:Length1]
    end
    expect(subset).not_to be_nil
    expect(subset.decoded_stream.bytesize).to be < ttf_data.bytesize
  end

  it "carries the image and Form XObjects in the output being compared" do
    parsed = Eikogram::Pdf.parse(write(build_document))
    subtypes = parsed.each_indirect_of(Eikogram::Pdf::Model::Cos::Stream).map { |o| o.value[:Subtype] }
    expect(subtypes).to include(:Image, :Form)
  end

  it "packs object streams in the Task::Optimize output being compared" do
    expect(write_optimized(build_document)).to match(%r{/Type\s*/ObjStm})
  end

  it "keeps the trailer /ID stable" do
    a = Eikogram::Pdf.parse(write(build_document)).trailer[:ID]
    b = Eikogram::Pdf.parse(write(build_document)).trailer[:ID]
    expect(a).to eq(b)
  end

  it "parses and rewrites one fixture to identical bytes" do
    fixture = write(build_document)
    first = write(Eikogram::Pdf.parse(fixture))
    second = write(Eikogram::Pdf.parse(fixture))
    expect(second).to eq(first)
  end
end
