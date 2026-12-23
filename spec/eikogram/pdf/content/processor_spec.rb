# frozen_string_literal: true

require "spec_helper"
require "stringio"

RSpec.describe Eikogram::Pdf::Content::Parser do
  def invocations(src)
    described_class.parse(src).each_invocation.to_a
  end

  it "parses a single no-arg operator" do
    list = invocations("q")
    expect(list.length).to eq(1)
    op, operands = list.first
    expect(op).to be(Eikogram::Pdf::Content::Operator::SaveGraphicsState)
    expect(operands).to eq([])
  end

  it "parses a path+paint sequence" do
    list = invocations("100 100 m 200 200 m S")
    expect(list.map { |op, _| op.name }).to eq(%w[m m S])
    expect(list[0][1]).to eq([100, 100])
    expect(list[2][1]).to eq([])
  end

  it "parses text with Tf, Tj, BT, ET" do
    list = invocations("BT /F1 12 Tf (Hello) Tj ET")
    expect(list.map { |op, _| op.name }).to eq(%w[BT Tf Tj ET])
    expect(list[1][1]).to eq([:F1, 12])
    expect(list[2][1]).to eq(["Hello".b])
  end

  it "parses TJ with a kerning array" do
    list = invocations("BT [(Hel)-50(lo)] TJ ET")
    expect(list[1][1]).to eq([["Hel".b, -50, "lo".b]])
  end

  it "parses re (rectangle) and fill" do
    list = invocations("10 20 100 200 re f")
    expect(list.map { |op, _| op.name }).to eq(%w[re f])
    expect(list[0][1]).to eq([10, 20, 100, 200])
  end

  it "parses color ops" do
    list = invocations("1 0 0 rg 0.5 G")
    expect(list[0][0].name).to eq("rg")
    expect(list[0][1]).to eq([1.0, 0.0, 0.0])
    expect(list[1][0].name).to eq("G")
    expect(list[1][1]).to eq([0.5])
  end
end

RSpec.describe Eikogram::Pdf::Content::Processor do
  let(:recorder) do
    Class.new(described_class) do
      attr_reader :events

      def initialize
        super
        @events = []
      end

      def paint_path(fill:, stroke:, close:, rule:)
        @events << [:paint_path, fill, stroke, close, rule]
      end

      def show_text(str)
        @events << [:show_text, str]
      end

      def show_text_array(arr)
        @events << [:show_text_array, arr]
      end

      def path_move_to(x, y)
        @events << [:move_to, x, y]
      end

      def path_line_to(x, y)
        @events << [:line_to, x, y]
      end
    end.new
  end

  it "walks a stream and dispatches operators" do
    recorder.process(<<~PDF)
      100 100 m 200 200 l S
      BT /F1 12 Tf (Hi) Tj ET
    PDF
    expect(recorder.events).to include(
      [:move_to, 100.0, 100.0],
      [:line_to, 200.0, 200.0],
      [:paint_path, false, true, false, :nonzero],
      [:show_text, "Hi".b]
    )
  end

  it "maintains a graphics-state stack via q/Q" do
    recorder.process("q 5 w Q")
    expect(recorder.graphics_state.line_width).to eq(1.0)
  end

  it "enforces the supplied nesting limit when processing content" do
    config = Eikogram::Pdf::Configuration.new("parser.max_nesting_depth" => 1)
    processor = described_class.new(config: config)

    expect { processor.process("[[]] TJ") }.to raise_error(Eikogram::Pdf::ParseError, /nesting depth/)
  end

  it "raises a positioned syntax error for too few operands" do
    expect { described_class.new.process("q << /K 1 >> BDC") }
      .to raise_error(Eikogram::Pdf::SyntaxError, "operator BDC takes 2 operands, got 1") { |error|
        expect(error.source_position).to eq(16)
      }
  end

  it "raises a syntax error for too many operands" do
    expect { described_class.new.process("1 2 3 Td") }
      .to raise_error(Eikogram::Pdf::SyntaxError, /Td takes 2 operands, got 3/)
  end

  it "accepts any operand count for operators with a rest parameter" do
    expect(described_class.new.process("1 2 q 0.5 scn 1 Q").state_stack).to be_empty
  end
end

RSpec.describe Eikogram::Pdf::Content::Processor, "#process" do
  let(:processor) do
    Class.new(described_class) do
      attr_reader :events, :painted_clip

      def initialize
        super
        @events = []
      end

      def begin_compatibility; @events << :begin; end
      def end_compatibility; @events << :end; end
      def paint_shading(name); @events << [:shading, name]; end
      def path_rectangle(*); end
      def path_end; end

      def paint_path(**)
        @painted_clip = graphics_state.clip_path
      end
    end.new
  end

  it "dispatches compatibility hooks and skips unknown operators and their operands" do
    processor.process("BX 1 2 privateOp /Sh1 sh EX 3 w")
    expect(processor.events).to eq([:begin, [:shading, :Sh1], :end])
    expect(processor.graphics_state.line_width).to eq(3)
  end

  it "applies re W n and restores the clip with Q" do
    processor.process("0 0 100 100 re W")
    expect(processor.graphics_state.clip_path).to eq([])
    processor.process("n")
    original_clip = processor.graphics_state.clip_path
    expect(original_clip.length).to eq(1)
    expect(original_clip.first[:rule]).to eq(:nonzero)
    expect(original_clip.first[:path]).to eq([
                                               ["re", [0, 0, 100, 100], Eikogram::Pdf::Model::Matrix.identity],
                                             ])

    processor.process("q 10 10 20 20 re W* n")
    expect(processor.graphics_state.clip_path.length).to eq(2)
    expect(processor.graphics_state.clip_path.last[:rule]).to eq(:even_odd)
    expect(original_clip.length).to eq(1)
    processor.process("Q")
    expect(processor.graphics_state.clip_path).to be(original_clip)
  end

  %w[S s f F f* B B* b b* n].each do |ending|
    it "applies a pending clip at #{ending}, even with overridden hooks" do
      processor.process("0 0 10 10 re W* #{ending}")
      expect(processor.graphics_state.clip_path.last[:rule]).to eq(:even_odd)
      processor.process("1 1 2 2 re n")
      expect(processor.graphics_state.clip_path.length).to eq(1)
    end
  end

  it "keeps the old clip while painting and applies the new clip afterward" do
    processor.process("0 0 10 10 re W S")
    expect(processor.painted_clip).to eq([])
    expect(processor.graphics_state.clip_path.length).to eq(1)
  end

  it "clears ended paths and retains transforms for each clipping command" do
    processor.process("0 0 1 1 re n 1 0 0 1 10 20 cm 0 0 m 5 5 l W n")
    path = processor.graphics_state.clip_path.first[:path]
    expect(path.map(&:first)).to eq(%w[m l])
    expect(path.first.last.transform_point(0, 0)).to eq([10, 20])
    expect(path).to be_frozen
    expect(path.first).to be_frozen
    expect(path.first[1]).to be_frozen
  end
end

RSpec.describe Eikogram::Pdf::Content::Processor, "#apply_extgstate" do
  let(:document) { Eikogram::Pdf::Document.new }
  let(:soft_mask) { { Type: :Mask, S: :Luminosity, G: Eikogram::Pdf::Model::Reference.new(99) } }
  let(:transparent) do
    document.add({ Type: :ExtGState, CA: 0.25, ca: 0.5, BM: :Multiply,
                   SMask: document.add(soft_mask).ref, LW: 4,
                   LC: 1, LJ: 2, ML: 3.5, D: [[3, 1], 2], AIS: true, TK: false }).ref
  end
  let(:resources) { { ExtGState: { GS1: transparent, GS2: { SMask: :None, BM: %i[Screen Normal] } } } }
  let(:processor) { described_class.new(resources: resources, document: document) }

  it "merges CA, ca, BM, SMask and LW from a referenced ExtGState" do
    processor.process("/GS1 gs")
    state = processor.graphics_state
    expect([state.stroke_alpha, state.fill_alpha, state.blend_mode]).to eq([0.25, 0.5, :Multiply])
    expect(state.soft_mask).to eq(soft_mask)
    expect(state.line_width).to eq(4.0)
    expect(processor.warnings).to be_empty
  end

  it "merges line cap, join, miter limit, dash, AIS and TK" do
    processor.process("/GS1 gs")
    state = processor.graphics_state
    expect([state.line_cap, state.line_join, state.miter_limit]).to eq([1, 2, 3.5])
    expect(state.dash_pattern).to eq([[3, 1], 2])
    expect(state.dash_pattern).to be_frozen
    expect([state.alpha_is_shape, state.text_knockout]).to eq([true, false])
  end

  it "clears the soft mask on /None and takes the first blend mode of an array" do
    processor.process("/GS1 gs /GS2 gs")
    expect(processor.graphics_state.soft_mask).to be_nil
    expect(processor.graphics_state.blend_mode).to eq(:Screen)
    expect(processor.graphics_state.fill_alpha).to eq(0.5)
  end

  it "restores the pre-gs values on Q" do
    processor.process("q /GS1 gs Q")
    state = processor.graphics_state
    expect([state.stroke_alpha, state.fill_alpha, state.blend_mode]).to eq([1.0, 1.0, :Normal])
    expect([state.soft_mask, state.line_width]).to eq([nil, 1.0])
  end

  it "sets the font and size from /Font" do
    font = document.add({ Type: :Font, Subtype: :Type1, BaseFont: :Helvetica })
    processor = described_class.new(resources: { ExtGState: { F: { Font: [font.ref, 9] } } },
                                    document: document)
    processor.process("/F gs")
    expect(processor.graphics_state.font).to eq([font.value, 9])
    expect(processor.graphics_state.text_state.font_size).to eq(9.0)
  end

  it "ignores entries of the wrong type" do
    processor = described_class.new(resources: { ExtGState: { X: { LW: :wide, CA: 0.3 } } })
    processor.process("/X gs")
    expect(processor.graphics_state.line_width).to eq(1.0)
    expect(processor.graphics_state.stroke_alpha).to eq(0.3)
  end

  it "records a warning for a name missing from the resources" do
    processor.process("/Nope gs 2 w", page: 3)
    expect(processor.warnings).to eq(
      [described_class::ExtGStateUnavailable.new(name: :Nope, page: 3, reason: :missing)]
    )
    expect(processor.graphics_state.line_width).to eq(2.0)
  end

  it "records a warning when there are no resources at all" do
    processor = described_class.new
    processor.process("/GS1 gs")
    expect(processor.warnings.map(&:reason)).to eq([:missing])
  end

  it "records a warning for an entry that does not resolve to a dictionary" do
    processor = described_class.new(resources: { ExtGState: { GS1: Eikogram::Pdf::Model::Reference.new(500) } },
                                    document: document)
    processor.process("/GS1 gs")
    expect(processor.warnings.map(&:reason)).to eq([:unreadable])
  end
end

RSpec.describe Eikogram::Pdf::Content::Processor, "#update_text_state" do
  let(:courier) { { Type: :Font, BaseFont: :Courier } }
  let(:processor) { described_class.new(resources: { ExtGState: { A: { Font: [courier, 12] } } }) }

  it "lets a later gs /Font replace the Tf font name and size" do
    processor.process("/F1 9 Tf /A gs")
    state = processor.graphics_state
    expect(state.font).to eq([courier, 12])
    expect([state.text_state.font_name, state.text_state.font_size]).to eq([nil, 12.0])
  end

  it "lets a later Tf clear the gs /Font font" do
    processor.process("/A gs /F1 9 Tf")
    state = processor.graphics_state
    expect(state.font).to be_nil
    expect([state.text_state.font_name, state.text_state.font_size]).to eq([:F1, 9.0])
  end
end
