# frozen_string_literal: true

require "spec_helper"

RSpec.describe Eikogram::Pdf::Content::Processor, "#invoke_xobject" do
  # Records the hooks a renderer would see.
  let(:recorder_class) do
    Class.new(described_class) do
      def events = (@events ||= [])

      def paint_path(**)
        events << [:paint_path, graphics_state.ctm, graphics_state.clip_path]
      end

      def paint_xobject(name, xobject) = events << [:paint_xobject, name, xobject]
      def begin_group(attributes) = events << [:begin_group, attributes]
      def end_group = events << [:end_group]
    end
  end

  let(:document) { Eikogram::Pdf::Document.new }

  def matrix = Eikogram::Pdf::Model::Matrix

  def add_stream(dict, bytes)
    oid = document.add({}).oid
    stream = Eikogram::Pdf::Model::Cos::Stream.new(dict, stream: bytes, oid: oid, document: document)
    document.register_override(stream)
    stream.ref
  end

  def form(bytes, **entries)
    add_stream({ Type: :XObject, Subtype: :Form, BBox: [0, 0, 10, 10] }.merge(entries), bytes)
  end

  def processor_for(resources, **opts)
    recorder_class.new(resources: resources, document: document, **opts)
  end

  describe "nested forms" do
    let(:inner) { form("0 0 m 5 5 l S", BBox: [1, 2, 6, 8], Matrix: [1, 0, 0, 1, 10, 20]) }
    let(:outer) do
      form("q /In Do Q", BBox: [0, 0, 50, 50], Matrix: [2, 0, 0, 2, 0, 0],
                         Resources: { XObject: { In: inner } })
    end
    let(:processor) { processor_for({ XObject: { Out: outer } }) }

    # Inner form space maps through the inner /Matrix (translate 10 20),
    # then the outer /Matrix (scale 2): (5, 5) -> (15, 25) -> (30, 50).
    it "paints the inner form's path with the combined CTM" do
      processor.process("/Out Do")
      ctm = processor.events.find { |event| event.first == :paint_path }[1]
      expect(ctm.transform_point(5, 5)).to eq([30.0, 50.0])
      expect(ctm).to eq(matrix.new(2, 0, 0, 2, 20, 40))
    end

    it "adds each form's BBox as a clip entry in that form's space" do
      processor.process("/Out Do")
      clips = processor.events.find { |event| event.first == :paint_path }[2]
      expect(clips.map { |entry| entry[:path] }).to eq(
        [
          [["re", [0.0, 0.0, 50.0, 50.0], matrix.new(2, 0, 0, 2, 0, 0)]],
          [["re", [1.0, 2.0, 5.0, 6.0], matrix.new(2, 0, 0, 2, 20, 40)]],
        ],
      )
      expect(clips.map { |entry| entry[:rule] }).to eq(%i[nonzero nonzero])
    end

    it "maps the form's coordinates through /Matrix before the parent CTM" do
      shifted = form("0 0 m 1 1 l S", Matrix: [2, 0, 0, 2, 0, 0])
      processor = processor_for({ XObject: { F: shifted } })
      processor.process("1 0 0 1 3 4 cm /F Do")
      ctm = processor.events.first[1]
      expect(ctm.transform_point(1, 1)).to eq([5.0, 6.0])
    end

    it "restores the graphics state, stack and resources after the form" do
      processor.process("1 0 0 1 3 4 cm /Out Do")
      expect(processor.graphics_state.ctm).to eq(matrix.translate(3, 4))
      expect(processor.graphics_state.clip_path).to be_empty
      expect(processor.state_stack).to be_empty
      expect(processor.resources).to eq({ XObject: { Out: outer } })
    end

    it "keeps a stray Q in a form from popping the parent's saved state" do
      stray = form("Q Q 2 w")
      processor = processor_for({ XObject: { S: stray } })
      processor.process("3 w q /S Do Q")
      expect(processor.graphics_state.line_width).to eq(3)
    end

    it "falls back to the parent's resources when the form has none" do
      image = add_stream({ Type: :XObject, Subtype: :Image, Width: 1, Height: 1 }, "\x00")
      processor = processor_for({ XObject: { F: form("/Im Do"), Im: image } })
      processor.process("/F Do")
      expect(processor.events.map { |event| event.take(2) }).to eq([%i[paint_xobject Im]])
      expect(processor.warnings).to be_empty
    end
  end

  describe "transparency groups" do
    it "brackets a grouped form's content with begin_group and end_group carrying I, K and CS" do
      grouped = form("0 0 m 1 1 l S", Group: { Type: :Group, S: :Transparency, I: true, K: true, CS: :DeviceRGB })
      processor = processor_for({ XObject: { G: grouped } })
      processor.process("/G Do")
      expect(processor.events.map(&:first)).to eq(%i[begin_group paint_path end_group])
      expect(processor.events.first[1]).to eq(
        described_class::GroupAttributes.new(subtype: :Transparency, isolated: true, knockout: true,
                                             color_space: :DeviceRGB),
      )
    end

    it "defaults I and K to false and CS to nil" do
      grouped = form("", Group: { S: :Transparency })
      processor = processor_for({ XObject: { G: grouped } })
      processor.process("/G Do")
      expect(processor.events.first[1]).to have_attributes(isolated: false, knockout: false, color_space: nil)
    end

    it "fires no group hooks for a form without /Group" do
      processor = processor_for({ XObject: { F: form("0 0 m 1 1 l S") } })
      processor.process("/F Do")
      expect(processor.events.map(&:first)).to eq([:paint_path])
    end
  end

  describe "other XObjects" do
    it "hands an Image XObject to paint_xobject" do
      image = add_stream({ Type: :XObject, Subtype: :Image, Width: 1, Height: 1 }, "\x00")
      processor = processor_for({ XObject: { Im: image } })
      processor.process("/Im Do")
      name, xobject = processor.events.first.drop(1)
      expect(name).to eq(:Im)
      expect(xobject).to be(document.resolve(image))
    end
  end

  describe "nesting limits" do
    it "raises the typed cycle error for spec/fixtures/pdfs/corpus/self_referencing_form.bin" do
      path = File.expand_path("../../../fixtures/pdfs/corpus/self_referencing_form.bin", __dir__)
      document = Eikogram::Pdf::Document.open(path)
      page = document.pages[0]
      processor = described_class.new(config: document.config, resources: page.resources, document: document)
      expect { processor.process(page.decoded_content) }.to raise_error(Eikogram::Pdf::XObjectNestingError) { |error|
        expect(error).to have_attributes(oid: 4, reason: :cycle, depth: 2)
      }
    end

    it "raises the typed depth error past content.max_form_depth" do
      config = Eikogram::Pdf::Configuration.new("content.max_form_depth" => 2)
      level3 = form("")
      level2 = form("/L3 Do", Resources: { XObject: { L3: level3 } })
      level1 = form("/L2 Do", Resources: { XObject: { L2: level2 } })
      processor = processor_for({ XObject: { L1: level1 } }, config: config)
      expect { processor.process("/L1 Do") }.to raise_error(Eikogram::Pdf::XObjectNestingError) { |error|
        expect(error).to have_attributes(oid: level3.oid, reason: :depth, depth: 3)
      }
    end

    it "allows the same form twice in sequence" do
      leaf = form("0 0 m 1 1 l S")
      processor = processor_for({ XObject: { F: leaf } })
      processor.process("/F Do /F Do")
      expect(processor.events.count { |event| event.first == :paint_path }).to eq(2)
    end
  end

  describe "unavailable XObjects" do
    it "records a :missing warning for a name not in the resources" do
      processor = processor_for({ XObject: {} })
      processor.process("/Nope Do 2 w", page: 3)
      expect(processor.warnings).to eq(
        [described_class::XObjectUnavailable.new(name: :Nope, page: 3, reason: :missing)],
      )
      expect(processor.graphics_state.line_width).to eq(2)
    end

    it "records a :missing warning without resources" do
      processor = described_class.new
      processor.process("/X Do")
      expect(processor.warnings.map(&:reason)).to eq([:missing])
    end

    it "records an :unreadable warning for an entry that is not a stream" do
      processor = processor_for({ XObject: { D: { Subtype: :Form }, R: Eikogram::Pdf::Model::Reference.new(500) } })
      processor.process("/D Do /R Do")
      expect(processor.warnings.map(&:reason)).to eq(%i[unreadable unreadable])
    end

    it "records an :unreadable warning for a form whose filter fails" do
      broken = form("not flate", Filter: :FlateDecode)
      processor = processor_for({ XObject: { B: broken } })
      processor.process("/B Do")
      expect(processor.warnings.map(&:reason)).to eq([:unreadable])
      expect(processor.state_stack).to be_empty
    end
  end
end
