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
  let(:png_path) { File.expand_path("../fixtures/images/test.png", __dir__) }

  def ttf_data
    head = "\x00".b * 54
    head[18, 2] = [1000].pack("n")
    hhea = "\x00".b * 36
    hhea[34, 2] = [3].pack("n")
    map = Array.new(256, 0)
    map[0x48] = 1
    cmap = [0, 1, 3, 1, 12].pack("n4N") + [0, 262, 0].pack("n3") + map.pack("C256")
    Pdfrb::Font::Sfnt.rebuild(
      "\x00\x01\x00\x00".b,
      "head" => head, "hhea" => hhea,
      "maxp" => [0x00010000, 3].pack("Nn") + ("\x00".b * 26),
      "hmtx" => [500, 0, 500, 0, 500, 0].pack("n6"),
      "loca" => [0, 6, 12, 18].pack("n4"),
      "glyf" => "\x00".b * 36, "cmap" => cmap
    )
  end

  def build_document
    doc = Pdfrb::Document.new
    page = doc.pages.add
    font = doc.fonts.add(StringIO.new(ttf_data))
    image = doc.images.add(png_path)
    form = doc.create_form_xobject(name: "Stamp", bbox: [0, 0, 50, 50])
    form.canvas.text("H", at: [5, 5], font: font, size: 12)
    form.register_on_page(page)

    canvas = page.canvas
    canvas.text("HH H", at: [72, 720], font: font, size: 24)
    canvas.draw_image(image, at: [72, 600], width: 40, height: 40)
    form.draw_on(canvas, at: [200, 600])
    doc
  end

  def write(doc)
    io = StringIO.new("".b)
    doc.write(io: io)
    io.string
  end

  def write_optimized(doc)
    io = StringIO.new("".b)
    Pdfrb::Task::Optimize.call(doc, io: io)
    io.string
  end

  it "writes a plain document identically twice" do
    expect(write(build_document)).to eq(write(build_document))
  end

  it "writes the same Document object identically twice" do
    doc = build_document
    expect(write(doc)).to eq(write(doc))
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
    expect(write_optimized(build_document)).to eq(write_optimized(build_document))
  end

  it "subsets the font in the output being compared" do
    parsed = Pdfrb.parse(write(build_document))
    subset = parsed.each_indirect_object.find do |o|
      o.is_a?(Pdfrb::Model::Cos::Stream) && o.value[:Length1]
    end
    expect(subset).not_to be_nil
    expect(subset.decoded_stream.bytesize).to be < ttf_data.bytesize
  end

  it "keeps the trailer /ID stable" do
    a = Pdfrb.parse(write(build_document)).trailer[:ID]
    b = Pdfrb.parse(write(build_document)).trailer[:ID]
    expect(a).to eq(b)
  end
end
