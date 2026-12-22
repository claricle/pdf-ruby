# frozen_string_literal: true

require "spec_helper"
require "stringio"

RSpec.describe Eikogram::Pdf::Task::FontInventory do
  let(:doc) { Eikogram::Pdf::Document.new }

  def parsed(document, corrupt: nil)
    output = StringIO.new("".b)
    document.write(io: output)
    if corrupt
      # Destroy just the header so the xref offsets of other objects stay valid.
      header = "#{corrupt.oid} #{corrupt.gen} obj"
      output.string.sub!(/^#{header}\b/, "%" * header.bytesize)
    end
    Eikogram::Pdf::Document.new(io: StringIO.new(output.string))
  end

  def font(name = :Helvetica, **fields)
    doc.add({ Type: :Font, Subtype: :Type1, BaseFont: name }.merge(fields))
  end

  def form(resources)
    object = doc.add({ Type: :XObject, Subtype: :Form,
                       BBox: [0, 0, 10, 10], Resources: resources },
                     type: Eikogram::Pdf::Model::Cos::Stream)
    object.stream = ""
    object
  end

  it "inventories standard and embedded TrueType fonts before and after parsing" do
    doc.pages.add
    doc.pages.add
    doc.fonts.add("Helvetica")
    name = "InventoryTest".encode(Encoding::UTF_16BE).b
    name_table = [0, 1, 18].pack("n3") +
      [3, 1, 0x409, 6, name.bytesize, 0].pack("n6") + name
    bytes = Eikogram::Pdf::Font::Sfnt.rebuild("\x00\x01\x00\x00".b, [["name", name_table]])
    doc.fonts.add(StringIO.new(bytes))

    [doc, parsed(doc)].each do |document|
      entries = described_class.call(document)
      expect(entries.size).to eq(2)
      standard = entries.find { |entry| entry.base_font == "Helvetica" }
      embedded = entries.find { |entry| entry.base_font == "InventoryTest" }
      expect(standard.to_h).to eq(base_font: "Helvetica", subset_tag: nil,
                                  subtype: :Type1, embedded: false,
                                  font_program: nil, page_indices: [0, 1])
      expect(embedded.to_h).to include(subtype: :TrueType, embedded: true,
                                       font_program: :truetype, page_indices: [0, 1])
      expect(embedded.subset_tag).to match(/\A[A-Z]{6}\z/)
    end
  end

  it "inherits indirect resources through multiple page-tree levels" do
    page = doc.pages.add
    root = doc.pages.pages_root
    resources = doc.add({ Font: doc.add({ F1: font.ref }).ref })
    root[:Resources] = resources.ref
    branch = doc.add({ Type: :Pages, Kids: [page.ref], Count: 1, Parent: root.ref })
    root[:Kids] = [branch.ref]
    page[:Parent] = branch.ref

    entry = described_class.call(parsed(doc)).first
    expect(entry.base_font).to eq("Helvetica")
    expect(entry.page_indices).to eq([0])
  end

  it "uses the nearest resources without merging ancestor resources" do
    doc.pages.pages_root[:Resources] = { Font: { F1: font.ref } }
    doc.pages.add[:Resources] = {}
    doc.pages.add[:Resources] = { Font: { F2: font(:Courier).ref } }

    entries = described_class.call(parsed(doc))
    expect(entries.map(&:base_font)).to eq(["Courier"])
    expect(entries.first.page_indices).to eq([1])
  end

  it "walks nested and cyclic Forms separately for each page" do
    shared_font = font(:"ABCDEF+FormFont")
    inner = form(doc.add({ Font: { F1: shared_font.ref } }).ref)
    outer = form({ XObject: doc.add({ Inner: inner.ref }).ref })
    doc.resolve(inner.value[:Resources])[:XObject] = { Outer: outer.ref }
    image = doc.add({ Subtype: :Image, Resources: { Font: { Ignore: font(:Courier).ref } } })
    doc.pages.add[:Resources] = { Font: { Alias: shared_font.ref },
                                  XObject: { Outer: outer.ref, Image: image.ref } }
    doc.pages.add[:Resources] = { XObject: { Inner: inner.ref } }

    entries = described_class.call(parsed(doc))
    expect(entries.size).to eq(1)
    expect(entries.first.to_h).to include(base_font: "FormFont", subset_tag: "ABCDEF",
                                          page_indices: [0, 1])
  end

  it "still finds Form fonts when the page font dictionary cannot be loaded" do
    fonts = doc.add({ F1: font.ref })
    nested = form({ Font: { F2: font(:Courier).ref } })
    doc.pages.add[:Resources] = { Font: fonts.ref, XObject: { X: nested.ref } }

    entries = described_class.call(parsed(doc, corrupt: fonts))
    expect(entries.map(&:base_font)).to eq(["Courier"])
  end

  it "keeps page and sibling Form fonts when an XObject cannot be loaded" do
    broken = form({ Font: { F1: font(:Times).ref } })
    sibling = form({ Font: { F2: font(:Courier).ref } })
    doc.pages.add[:Resources] = { Font: { F3: font.ref },
                                  XObject: { Broken: broken.ref, Sibling: sibling.ref } }

    entries = described_class.call(parsed(doc, corrupt: broken))
    expect(entries.map(&:base_font)).to contain_exactly("Helvetica", "Courier")
  end

  it "deduplicates object ids across aliases and keeps distinct same-name fonts" do
    first = font
    second = font
    doc.pages.add[:Resources] = { Font: { F1: first.ref, Alias: first, F2: second.ref } }
    doc.pages.add[:Resources] = { Font: { OtherName: second.ref } }

    entries = described_class.call(doc)
    expect(entries.map(&:base_font)).to eq(["Helvetica", "Helvetica"])
    expect(entries.map(&:page_indices)).to eq([[0], [0, 1]])
  end

  it "keeps direct dictionaries distinct while deduplicating a shared dictionary" do
    first = { Type: :Font, Subtype: :Type1, BaseFont: :Helvetica }
    doc.pages.add[:Resources] = { Font: { A: first, B: first, C: first.dup } }

    expect(described_class.call(doc).size).to eq(2)
  end

  it "uses the model classifications for composite and Type3 fonts" do
    program = doc.add({}, type: Eikogram::Pdf::Model::Cos::Stream)
    program.stream = "font bytes"
    descriptor = doc.add({ Type: :FontDescriptor, FontFile2: program.ref })
    descendant = font(:Composite, Subtype: :CIDFontType2, FontDescriptor: descriptor.ref)
    composite = font(:Composite, Subtype: :Type0, DescendantFonts: doc.add([descendant.ref]).ref)
    type3 = font(:Glyphs, Subtype: :Type3, CharProcs: {})
    doc.pages.add[:Resources] = { Font: { F1: composite.ref, F2: type3.ref } }

    entries = described_class.call(parsed(doc))
    expect(entries.map(&:embedded)).to eq([true, true])
    expect(entries.map(&:subtype)).to eq([:Type0, :Type3])
    expect(entries.map(&:font_program)).to eq([:truetype, :type3])
  end

  it "classifies FontFile3 references in direct font descriptors" do
    program = doc.add({ Subtype: :OpenType }, type: Eikogram::Pdf::Model::Cos::Stream)
    program.stream = "OTTOfont data"
    embedded = font(:DirectDescriptor, FontDescriptor: { FontFile3: program.ref })
    doc.pages.add[:Resources] = { Font: { F1: embedded.ref } }

    entry = described_class.call(parsed(doc)).first
    expect(entry.to_h).to include(subtype: :Type1, embedded: true, font_program: :opentype_cff)
  end

  it "records broken font dictionaries and continues to healthy fonts" do
    missing_type = doc.add({ BaseFont: :MissingType })
    broken_descriptor = font(:BrokenDescriptor, FontDescriptor: 123)
    invalid_type = font(:InvalidType, Subtype: 123)
    doc.pages.add[:Resources] = { Font: { Missing: missing_type.ref,
                                          Broken: broken_descriptor.ref,
                                          Invalid: invalid_type.ref, Good: font.ref } }

    entries = described_class.call(parsed(doc))
    expect(entries.size).to eq(4)
    entries.first(3).each do |entry|
      expect(entry.to_h).to include(subtype: nil, font_program: nil,
                                    embedded: false, page_indices: [0])
    end
    expect(entries.map(&:base_font)).to eq(%w[MissingType BrokenDescriptor InvalidType Helvetica])
    expect(entries.last.subtype).to eq(:Type1)
  end

  it "retains unresolved font references and non-dictionary font values" do
    missing = Eikogram::Pdf::Model::Reference.new(9999)
    doc.pages.add[:Resources] = { Font: { Missing: missing, Alias: missing, Invalid: 42 } }

    entries = described_class.call(doc)
    expect(entries.size).to eq(2)
    expect(entries.map(&:subtype)).to eq([nil, nil])
    expect(entries.map(&:font_program)).to eq([nil, nil])
  end

  it "retains a font reference when resolving it raises" do
    broken = font.ref
    doc.pages.add[:Resources] = { Font: { Broken: broken, Good: font(:Courier).ref } }
    allow(doc).to receive(:resolve).and_call_original
    allow(doc).to receive(:resolve).with(broken).and_raise(Eikogram::Pdf::Error, "broken font")

    entries = described_class.call(doc)
    expect(entries.size).to eq(2)
    expect(entries.first.to_h).to include(subtype: nil, font_program: nil, page_indices: [0])
    expect(entries.last.base_font).to eq("Courier")
  end

  it "returns frozen entries, names, tags and page lists" do
    doc.pages.add[:Resources] = { Font: { F1: font(:"ABCDEF+FrozenFont").ref } }
    entry = described_class.call(doc).first

    expect(entry).to be_frozen
    expect(entry.base_font).to be_frozen
    expect(entry.subset_tag).to be_frozen
    expect(entry.page_indices).to be_frozen
    expect { entry.page_indices << 2 }.to raise_error(FrozenError)
    expect { entry.embedded = true }.to raise_error(FrozenError)
  end

  it "splits only six uppercase letters followed by a plus as a subset tag" do
    names = %i[ABCDE+Short abcdef+Lower ABCDEFG+Long Ordinary ABCDEF+Subset]
    doc.pages.add[:Resources] = { Font: names.to_h { |name| [name, font(name).ref] } }

    entries = described_class.call(doc)
    expect(entries.map(&:base_font)).to eq([*names.first(4).map(&:to_s), "Subset"])
    expect(entries.map(&:subset_tag)).to eq([nil, nil, nil, nil, "ABCDEF"])
  end

  it "returns an empty inventory for pages without fonts" do
    doc.pages.add
    expect(described_class.call(parsed(doc))).to eq([])
  end
end
