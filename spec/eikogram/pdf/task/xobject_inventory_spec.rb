# frozen_string_literal: true

require "spec_helper"
require "stringio"

RSpec.describe Eikogram::Pdf::Task::XObjectInventory do
  let(:doc) { Eikogram::Pdf::Document.new }

  def parsed(document)
    output = StringIO.new("".b)
    document.write(io: output)
    Eikogram::Pdf::Document.new(io: StringIO.new(output.string))
  end

  def image(**fields)
    object = doc.add({ Type: :XObject, Subtype: :Image, Width: 4, Height: 2,
                       ColorSpace: :DeviceRGB, BitsPerComponent: 8 }.merge(fields),
                     type: Eikogram::Pdf::Model::Cos::Stream)
    object.stream = "x" * 24
    object
  end

  def form(**fields)
    object = doc.add({ Type: :XObject, Subtype: :Form, BBox: [0, 0, 10, 20] }.merge(fields),
                     type: Eikogram::Pdf::Model::Cos::Stream)
    object.stream = ""
    object
  end

  it "describes an image with an SMask" do
    mask = image(ColorSpace: :DeviceGray)
    photo = image(SMask: mask.ref, Filter: :DCTDecode)
    doc.pages.add[:Resources] = { XObject: { Im1: photo.ref } }

    [doc, parsed(doc)].each do |document|
      entries = described_class.call(document)
      found = entries.find(&:smask)
      expect(found.to_h).to include(kind: :Image, width: 4, height: 2, bits_per_component: 8,
                                    color_space: :DeviceRGB, filters: [:DCTDecode],
                                    smask: true, page_indices: [0])
      expect(found).to be_frozen
    end
  end

  it "describes a form with a transparency Group" do
    group = { S: :Transparency, CS: :DeviceRGB, I: true, K: false }
    doc.pages.add[:Resources] = { XObject: { Fm1: form(Group: group).ref } }

    [doc, parsed(doc)].each do |document|
      entry = described_class.call(document).first
      expect(entry.to_h).to include(kind: :Form, bbox: [0, 0, 10, 20], group: :Transparency,
                                    group_color_space: :DeviceRGB, isolated: true,
                                    knockout: false, smask: nil)
    end
  end

  it "lists a shared XObject once with every page index, including through a Form" do
    shared = image
    wrapper = form(Resources: { XObject: { Im: shared.ref } })
    doc.pages.add[:Resources] = { XObject: { A: shared.ref } }
    doc.pages.add[:Resources] = { XObject: { W: wrapper.ref } }

    [doc, parsed(doc)].each do |document|
      entries = described_class.call(document)
      expect(entries.map(&:kind)).to contain_exactly(:Image, :Form)
      expect(entries.find { |e| e.kind == :Image }.page_indices).to eq([0, 1])
      expect(entries.find { |e| e.kind == :Form }.page_indices).to eq([1])
    end
  end

  it "keeps an unreadable XObject listed with nil details" do
    doc.pages.add[:Resources] = { XObject: { Bad: 42 } }

    entry = described_class.call(doc).first
    expect(entry.kind).to be_nil
    expect(entry.width).to be_nil
    expect(entry.page_indices).to eq([0])
  end

  it "lists an unreadable XObject shared across pages once, keyed by its reference" do
    broken = image
    doc.pages.add[:Resources] = { XObject: { X: Eikogram::Pdf::Model::Reference.new(broken.oid) } }
    doc.pages.add[:Resources] = { XObject: { X: Eikogram::Pdf::Model::Reference.new(broken.oid) } }
    allow(doc).to receive(:resolve).and_call_original
    allow(doc).to receive(:resolve).with(broken.ref).and_raise(Eikogram::Pdf::Error, "broken xobject")

    entries = described_class.call(doc)
    expect(entries.size).to eq(1)
    expect(entries.first.to_h).to include(oid: broken.oid, kind: nil, page_indices: [0, 1])
  end
end
