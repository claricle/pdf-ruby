# frozen_string_literal: true

require "spec_helper"

RSpec.describe Eikogram::Pdf::Content::Processor, "#paint_xobject" do
  # Records the hooks a renderer would see.
  let(:recorder_class) do
    Class.new(described_class) do
      def events = (@events ||= [])

      def paint_path(**)
        events << [:paint_path, graphics_state.ctm, graphics_state.clip_path]
      end

      def draw_image(image, _graphics_state) = events << [:draw_image, image]
      def begin_transparency_group(group, _graphics_state) = events << [:begin_group, group]
      def end_transparency_group(group) = events << [:end_group, group]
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

    it "paints the inner form's path with both forms' /Matrix concatenated onto the CTM" do
      processor.process("/Out Do")
      ctm = processor.events.find { |event| event.first == :paint_path }[1]
      expect(ctm).to eq(matrix.new(1, 0, 0, 1, 10, 20) * matrix.new(2, 0, 0, 2, 0, 0))
    end

    it "adds each form's /BBox as a clip entry in that form's space" do
      processor.process("/Out Do")
      clips = processor.events.find { |event| event.first == :paint_path }[2]
      outer_ctm = matrix.new(2, 0, 0, 2, 0, 0)
      inner_ctm = matrix.new(1, 0, 0, 1, 10, 20) * outer_ctm
      expect(clips).to eq(
        [
          { path: [["re", [0, 0, 50, 50], outer_ctm]], rule: :nonzero },
          { path: [["re", [1, 2, 5, 6], inner_ctm]], rule: :nonzero },
        ],
      )
    end

    it "restores the graphics state, stack and resources after the form" do
      processor.process("1 0 0 1 3 4 cm /Out Do")
      expect(processor.graphics_state.ctm).to eq(matrix.translate(3, 4))
      expect(processor.graphics_state.clip_path).to be_empty
      expect(processor.state_stack).to be_empty
      expect(processor.resources).to eq({ XObject: { Out: outer } })
    end

    it "falls back to the parent's resources when the form has none" do
      image = add_stream({ Type: :XObject, Subtype: :Image, Width: 1, Height: 1 }, "\x00")
      processor = processor_for({ XObject: { F: form("/Im Do"), Im: image } })
      processor.process("/F Do")
      expect(processor.events.map(&:first)).to eq([:draw_image])
      expect(processor.warnings).to be_empty
    end
  end

  describe "transparency groups" do
    it "brackets a grouped form's content with the group hooks carrying I, K and CS" do
      group = { Type: :Group, S: :Transparency, I: true, K: true, CS: :DeviceRGB }
      processor = processor_for({ XObject: { G: form("0 0 m 1 1 l S", Group: group) } })
      processor.process("/G Do")
      expect(processor.events.map(&:first)).to eq(%i[begin_group paint_path end_group])
      expect(processor.events.first[1]).to eq(
        described_class::TransparencyGroup.new(isolated: true, knockout: true, color_space: :DeviceRGB),
      )
    end

    it "defaults I and K to false and CS to nil" do
      processor = processor_for({ XObject: { G: form("", Group: { S: :Transparency }) } })
      processor.process("/G Do")
      expect(processor.events.first[1]).to have_attributes(isolated: false, knockout: false, color_space: nil)
    end

    it "fires no group hooks for a form without /Group" do
      processor = processor_for({ XObject: { F: form("0 0 m 1 1 l S") } })
      processor.process("/F Do")
      expect(processor.events.map(&:first)).to eq([:paint_path])
    end
  end

  describe "nesting limits" do
    it "raises FormRecursionError for spec/fixtures/pdfs/corpus/self_referencing_form.bin instead of looping" do
      path = File.expand_path("../../../fixtures/pdfs/corpus/self_referencing_form.bin", __dir__)
      document = Eikogram::Pdf::Document.open(path)
      page = document.pages[0]
      processor = described_class.new(config: document.config, resources: page.resources, document: document)
      expect { processor.process(page.decoded_content) }
        .to raise_error(Eikogram::Pdf::FormRecursionError, /invokes itself/) { |error|
          expect(error).to have_attributes(oid: 4, gen: 0)
        }
    end

    it "allows the same form twice in sequence" do
      processor = processor_for({ XObject: { F: form("0 0 m 1 1 l S") } })
      processor.process("/F Do /F Do")
      expect(processor.events.count { |event| event.first == :paint_path }).to eq(2)
    end
  end

  describe "unavailable XObjects" do
    it "records a :missing warning for a name not in the resources and carries on" do
      processor = processor_for({ XObject: {} })
      processor.process("/Nope Do 2 w", page: 3)
      expect(processor.warnings).to eq(
        [described_class::XObjectUnavailable.new(name: :Nope, page: 3, reason: :missing)],
      )
      expect(processor.graphics_state.line_width).to eq(2)
    end

    it "records an :unreadable warning for a form whose filter fails" do
      processor = processor_for({ XObject: { B: form("not flate", Filter: :FlateDecode) } })
      processor.process("/B Do")
      expect(processor.warnings.map(&:reason)).to eq([:unreadable])
      expect(processor.state_stack).to be_empty
    end
  end
end
