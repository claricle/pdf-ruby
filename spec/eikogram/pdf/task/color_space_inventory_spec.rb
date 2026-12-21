# frozen_string_literal: true

require "spec_helper"
require "stringio"

RSpec.describe Eikogram::Pdf::Task::ColorSpaceInventory do
  let(:doc) { Eikogram::Pdf::Document.new }

  def parsed(document)
    output = StringIO.new("".b)
    document.write(io: output)
    Eikogram::Pdf::Document.new(io: StringIO.new(output.string))
  end

  def icc(components, **fields)
    object = doc.add({ N: components }.merge(fields), type: Eikogram::Pdf::Model::Cos::Stream)
    object.stream = "profile"
    object
  end

  def form(resources)
    object = doc.add({ Type: :XObject, Subtype: :Form,
                       BBox: [0, 0, 10, 10], Resources: resources },
                     type: Eikogram::Pdf::Model::Cos::Stream)
    object.stream = ""
    object
  end

  def inventory(document)
    described_class.call(document).to_h { |entry| [entry.name, entry] }
  end

  it "lists device colour spaces with component counts and page indices" do
    doc.pages.add[:Resources] = { ColorSpace: { G: :DeviceGray, C: :DeviceRGB } }
    doc.pages.add[:Resources] = { ColorSpace: { C: :DeviceRGB, K: :DeviceCMYK } }

    [doc, parsed(doc)].each do |document|
      entries = inventory(document)
      expect(entries.keys).to contain_exactly("G", "C", "K")
      expect(entries["G"].to_h).to include(family: :DeviceGray, components: 1, page_indices: [0])
      expect(entries["C"].to_h).to include(family: :DeviceRGB, components: 3, page_indices: [0, 1])
      expect(entries["K"].to_h).to include(family: :DeviceCMYK, components: 4, page_indices: [1])
    end
  end

  it "reports ICCBased N and alternate, direct or through an indirect array" do
    profile = icc(4, Alternate: :DeviceCMYK)
    array = doc.add([:ICCBased, profile.ref])
    doc.pages.add[:Resources] = { ColorSpace: { Direct: [:ICCBased, profile.ref],
                                                Indirect: array.ref,
                                                NoAlt: [:ICCBased, icc(3).ref] } }

    [doc, parsed(doc)].each do |document|
      entries = inventory(document)
      expect(entries["Direct"].to_h).to include(family: :ICCBased, components: 4, icc_n: 4,
                                                alternate: :DeviceCMYK)
      expect(entries["Indirect"].icc_n).to eq(4)
      expect(entries["NoAlt"].to_h).to include(icc_n: 3, alternate: nil)
    end
  end

  it "reports Separation and DeviceN colorant names and alternate" do
    tint = { FunctionType: 2, Domain: [0, 1], N: 1 }
    doc.pages.add[:Resources] = {
      ColorSpace: { Spot: [:Separation, :"PANTONE 185 C", :DeviceCMYK, tint],
                    Multi: [:DeviceN, %i[Cyan Spot2 Black], :DeviceRGB, tint] },
    }

    [doc, parsed(doc)].each do |document|
      entries = inventory(document)
      expect(entries["Spot"].to_h).to include(family: :Separation, components: 1,
                                              colorant_names: ["PANTONE 185 C"],
                                              alternate: :DeviceCMYK)
      expect(entries["Multi"].to_h).to include(family: :DeviceN, components: 3,
                                               colorant_names: %w[Cyan Spot2 Black],
                                               alternate: :DeviceRGB)
    end
  end

  it "reports Indexed base and Pattern, Lab and Cal families" do
    doc.pages.add[:Resources] = {
      ColorSpace: { Idx: [:Indexed, [:ICCBased, icc(3).ref], 1, "abcdef"],
                    Pat: [:Pattern, :DeviceRGB],
                    PlainPat: :Pattern,
                    Lab1: [:Lab, { WhitePoint: [0.95, 1, 1.09] }],
                    Cal: [:CalGray, { WhitePoint: [0.95, 1, 1.09] }] },
    }

    [doc, parsed(doc)].each do |document|
      entries = inventory(document)
      expect(entries["Idx"].to_h).to include(family: :Indexed, components: 1, base: :ICCBased)
      expect(entries["Pat"].to_h).to include(family: :Pattern, base: :DeviceRGB, components: 3)
      expect(entries["PlainPat"].to_h).to include(family: :Pattern, base: nil, components: nil)
      expect(entries["Lab1"].to_h).to include(family: :Lab, components: 3)
      expect(entries["Cal"].to_h).to include(family: :CalGray, components: 1)
    end
  end

  it "unwraps indirect names and integers in families, ICC N, bases and colorants" do
    rgb = doc.add(:DeviceRGB)
    spot = doc.add(:Spot)
    profile = icc(doc.add(4).ref)
    doc.pages.add[:Resources] = {
      ColorSpace: { CSRef: rgb.ref,
                    ICCNRef: [:ICCBased, profile.ref],
                    IdxRef: [:Indexed, rgb.ref, 0, "abc"],
                    SepRef: [:Separation, spot.ref, rgb.ref, {}] },
    }

    [doc, parsed(doc)].each do |document|
      entries = inventory(document)
      expect(entries["CSRef"].to_h).to include(family: :DeviceRGB, components: 3)
      expect(entries["ICCNRef"].to_h).to include(family: :ICCBased, icc_n: 4, components: 4)
      expect(entries["IdxRef"].to_h).to include(family: :Indexed, base: :DeviceRGB)
      expect(entries["SepRef"].to_h).to include(colorant_names: ["Spot"], components: 1,
                                                alternate: :DeviceRGB)
    end
  end

  it "takes a Pattern's component count from any base family, but not from a Pattern base" do
    doc.pages.add[:Resources] = {
      ColorSpace: { PatSep: [:Pattern, [:Separation, :X, :DeviceRGB, {}]],
                    PatN: [:Pattern, [:DeviceN, %i[A B], :DeviceCMYK, {}]],
                    PatIdx: [:Pattern, [:Indexed, :DeviceRGB, 0, "abc"]],
                    PatPat: [:Pattern, [:Pattern, :DeviceRGB]] },
    }

    [doc, parsed(doc)].each do |document|
      entries = inventory(document)
      expect(entries["PatSep"].to_h).to include(family: :Pattern, base: :Separation, components: 1)
      expect(entries["PatN"].to_h).to include(base: :DeviceN, components: 2)
      expect(entries["PatIdx"].to_h).to include(base: :Indexed, components: 1)
      expect(entries["PatPat"].to_h).to include(base: :Pattern, components: nil)
    end
  end

  it "walks nested and cyclic Forms and inherited resources" do
    inner = form({ ColorSpace: { InnerCS: [:Separation, :Gold, :DeviceRGB, {}] } })
    outer = form({ XObject: { Inner: inner.ref } })
    doc.resolve(inner.value[:Resources])[:XObject] = { Outer: outer.ref }
    doc.pages.pages_root[:Resources] = { ColorSpace: { Inherited: :DeviceGray } }
    doc.pages.add
    doc.pages.add[:Resources] = { XObject: { Outer: outer.ref } }

    [doc, parsed(doc)].each do |document|
      entries = inventory(document)
      expect(entries.keys).to contain_exactly("Inherited", "InnerCS")
      expect(entries["Inherited"].page_indices).to eq([0])
      expect(entries["InnerCS"].to_h).to include(family: :Separation, colorant_names: ["Gold"],
                                                 page_indices: [1])
    end
  end

  it "keeps differing colour spaces under one resource name as separate entries" do
    doc.pages.add[:Resources] = { ColorSpace: { CS0: :DeviceRGB } }
    doc.pages.add[:Resources] = { ColorSpace: { CS0: :DeviceGray } }

    entries = described_class.call(parsed(doc))
    expect(entries.map(&:family)).to eq(%i[DeviceRGB DeviceGray])
  end

  it "keeps unreadable colour spaces visible and returns frozen entries" do
    doc.pages.add[:Resources] = { ColorSpace: { Bad: 42, Good: :DeviceRGB } }

    entries = described_class.call(parsed(doc))
    expect(entries.map(&:name)).to contain_exactly("Bad", "Good")
    expect(entries.find { |entry| entry.name == "Bad" }.family).to be_nil
    expect(entries).to all(be_frozen)
    expect(entries.map(&:page_indices)).to all(be_frozen)
  end
end
