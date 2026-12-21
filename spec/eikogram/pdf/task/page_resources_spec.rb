# frozen_string_literal: true

require "spec_helper"
require "stringio"

RSpec.describe Eikogram::Pdf::Task::PageResources do
  let(:doc) { Eikogram::Pdf::Document.new }

  def parsed(document)
    output = StringIO.new("".b)
    document.write(io: output)
    Eikogram::Pdf::Document.new(io: StringIO.new(output.string))
  end

  def form(resources)
    object = doc.add({ Type: :XObject, Subtype: :Form,
                       BBox: [0, 0, 10, 10], Resources: resources },
                     type: Eikogram::Pdf::Model::Cos::Stream)
    object.stream = ""
    object
  end

  def names(document, category)
    walker = described_class.new(document)
    document.pages.map do |page|
      found = []
      walker.each(page, category) { |name, _value| found << name }
      found
    end
  end

  it "yields the named category from the nearest inherited resources only" do
    doc.pages.pages_root[:Resources] = { ColorSpace: { A: :DeviceRGB }, Font: { F1: 1 } }
    doc.pages.add
    doc.pages.add[:Resources] = { ColorSpace: { B: :DeviceGray } }

    [doc, parsed(doc)].each do |document|
      expect(names(document, :ColorSpace)).to eq([[:A], [:B]])
      expect(names(document, :Font)).to eq([[:F1], []])
    end
  end

  it "descends into nested Forms once, even when they form a cycle" do
    inner = form({ ColorSpace: { Inner: :DeviceCMYK } })
    outer = form({ ColorSpace: { Outer: :DeviceRGB }, XObject: { Inner: inner.ref } })
    doc.resolve(inner.value[:Resources])[:XObject] = { Outer: outer.ref }
    image = doc.add({ Type: :XObject, Subtype: :Image, Resources: { ColorSpace: { Img: :DeviceGray } } },
                    type: Eikogram::Pdf::Model::Cos::Stream)
    image.stream = ""
    doc.pages.add[:Resources] = { XObject: { Outer: outer.ref, Im: image.ref } }

    [doc, parsed(doc)].each do |document|
      expect(names(document, :ColorSpace).first).to contain_exactly(:Outer, :Inner)
    end
  end

  it "unwraps typed dictionaries and ignores values that are not dictionaries" do
    walker = described_class.new(doc)
    dict = doc.add({ Key: 1 })

    expect(walker.dictionary(dict.ref)).to include(Key: 1)
    expect(walker.dictionary(42)).to eq({})
    expect(walker.dictionary(nil)).to eq({})
  end
end
