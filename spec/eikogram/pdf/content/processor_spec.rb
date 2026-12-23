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

RSpec.describe Eikogram::Pdf::Content::Processor, "#apply_extgstate and #paint_shading" do
  let(:shading_dict) { { ShadingType: 2, ColorSpace: :DeviceRGB, Coords: [0, 0, 1, 1] } }
  let(:resources) do
    gs1 = { Type: :ExtGState, CA: 0.5, ca: 0.25, BM: :Multiply, LW: 4, LC: 1, LJ: 2,
            ML: 7, D: [[3, 1], 2], OP: true, OPM: 1, AIS: true, SMask: :None }
    Eikogram::Pdf::Model::Type::Resources.new({ ExtGState: { GS1: gs1 }, Shading: { Sh1: shading_dict } })
  end
  let(:recorder_class) do
    Class.new(described_class) do
      attr_reader :drawn

      def draw_shading(shading, graphics_state)
        (@drawn ||= []) << [shading, graphics_state]
      end
    end
  end

  it "applies ExtGState values on gs and restores them with q/Q" do
    processor = recorder_class.new
    processor.process("q /GS1 gs", resources: resources)
    expect(processor.graphics_state).to have_attributes(
      stroke_alpha: 0.5, fill_alpha: 0.25, blend_mode: :Multiply,
      line_width: 4.0, line_cap: 1, line_join: 2, miter_limit: 7.0,
      dash_pattern: [[3, 1], 2], overprint: true, overprint_mode: 1,
      alpha_is_shape: true, soft_mask: nil
    )
    processor.process("Q")
    expect(processor.graphics_state).to have_attributes(stroke_alpha: 1.0, fill_alpha: 1.0,
                                                        blend_mode: :Normal, line_width: 1.0)
    expect(processor.warnings).to be_empty
  end

  it "reads resources from the page" do
    page = Eikogram::Pdf::Model::Type::Page.new({ Resources: resources })
    processor = recorder_class.new
    processor.process("3 w /GS1 gs", page: page)
    expect(processor.graphics_state.line_width).to eq(4.0)
  end

  it "gives sh the typed shading and the current graphics state" do
    processor = recorder_class.new
    processor.process("/GS1 gs /Sh1 sh", resources: resources)
    shading, state = processor.drawn.first
    expect(shading).to be_a(Eikogram::Pdf::Model::Type::Shading)
    expect(shading.shading_type).to eq(2)
    expect(state.fill_alpha).to eq(0.25)
  end

  it "warns about missing resources instead of raising" do
    processor = recorder_class.new
    expect { processor.process("/Nope gs /Gone sh", resources: resources) }.not_to raise_error
    missing = described_class::MissingResource
    expect(processor.warnings).to eq(
      [missing.new(category: :ExtGState, name: :Nope, page: nil),
       missing.new(category: :Shading, name: :Gone, page: nil)],
    )
    expect(processor.drawn).to be_nil
  end

  it "warns when there are no resources at all" do
    processor = recorder_class.new.process("/GS1 gs")
    expect(processor.warnings.map(&:category)).to eq([:ExtGState])
  end

  it "keeps resources from an earlier process call" do
    processor = recorder_class.new
    processor.process("/GS1 gs", resources: resources)
    processor.process("q /GS1 gs /Sh1 sh Q")
    expect(processor.warnings).to be_empty
    expect(processor.drawn.length).to eq(1)
  end

  it "skips wrongly typed ExtGState values with a warning instead of raising" do
    res = Eikogram::Pdf::Model::Type::Resources.new({ ExtGState: { G: { CA: "x", LW: :a, ca: 0.5, D: :bad } } })
    processor = recorder_class.new
    expect { processor.process("/G gs", resources: res) }.not_to raise_error
    expect(processor.graphics_state).to have_attributes(stroke_alpha: 1.0, line_width: 1.0, fill_alpha: 0.5)
    expect(processor.warnings.map(&:key)).to contain_exactly(:CA, :LW, :D)
    expect(processor.warnings).to all(be_a(described_class::InvalidExtGState))
  end

  it "copies the ExtGState /D dash array so changing the graphics state leaves typed resources alone" do
    res = Eikogram::Pdf::Model::Type::Resources.new({ ExtGState: { G: { D: [[3, 1], 2] } } })
    recorder_class.new.process("/G gs", resources: res).graphics_state.dash_pattern[0] << 99
    expect(res[:ExtGState][:G][:D].to_a[0].to_a).to eq([3, 1])
    fresh = recorder_class.new.process("/G gs", resources: res)
    expect(fresh.graphics_state.dash_pattern).to eq([[3, 1], 2])
  end

  it "copies the ExtGState /D dash array so changing the graphics state leaves a plain Hash alone" do
    res = { ExtGState: { G: { D: [[3, 1], 2] } } }
    recorder_class.new.process("/G gs", resources: res).graphics_state.dash_pattern[0] << 42
    expect(res).to eq({ ExtGState: { G: { D: [[3, 1], 2] } } })
  end

  it "warns and skips the hook for invalid shadings and non-dictionary entries" do
    res = Eikogram::Pdf::Model::Type::Resources.new({ Shading: { S1: { ShadingType: 9 }, S2: {}, S3: 5 } })
    processor = recorder_class.new
    expect { processor.process("/S1 sh /S2 sh /S3 sh", resources: res) }.not_to raise_error
    expect(processor.drawn).to be_nil
    expect(processor.warnings).to all(be_a(described_class::InvalidShading))
    expect(processor.warnings.map(&:name)).to eq(%i[S1 S2 S3])
  end

  it "gives sh typed stream shadings (types 4-7) in hash form" do
    [4, 7].each do |type|
      res = Eikogram::Pdf::Model::Type::Resources.new({ Shading: { S: { ShadingType: type } } })
      shading = recorder_class.new.process("/S sh", resources: res).drawn.first.first
      expect(shading).to be_a(Eikogram::Pdf::Model::Type.const_get("ShadingType#{type}"))
    end
  end

  it "gives sh a typed ShadingType4 for a parsed stream shading" do
    doc = Eikogram::Pdf::Document.new
    sh = doc.add({ ShadingType: 4, ColorSpace: :DeviceRGB, BitsPerCoordinate: 8,
                   BitsPerComponent: 8, BitsPerFlag: 8, Decode: [0, 1] * 5 },
                 type: Eikogram::Pdf::Model::Cos::Stream)
    sh.stream = "abc"
    doc.pages.add[:Resources] = { Shading: { S: sh.ref } }
    out = StringIO.new("".b)
    doc.write(io: out)
    page = Eikogram::Pdf::Document.new(io: StringIO.new(out.string)).pages.first
    shading = recorder_class.new.process("/S sh", page: page).drawn.first.first
    expect(shading).to be_a(Eikogram::Pdf::Model::Type::ShadingType4)
    expect(shading.stream).to eq("abc")
  end

  context "with indirect references in a parsed document's resources" do
    def parsed_page
      doc = Eikogram::Pdf::Document.new
      gs = doc.add({ Type: :ExtGState, CA: 0.5, ca: 0.25, BM: :Multiply, D: [[2, 1], 0], LW: 3 })
      sh = doc.add({ ShadingType: 2, ColorSpace: :DeviceRGB, Coords: [0, 0, 1, 1] })
      doc.pages.add[:Resources] = { ExtGState: { G: gs.ref }, Shading: { S: sh.ref } }
      output = StringIO.new("".b)
      doc.write(io: output)
      Eikogram::Pdf::Document.new(io: StringIO.new(output.string)).pages.first
    end

    it "resolves gs through the reference" do
      processor = recorder_class.new.process("/G gs", page: parsed_page)
      expect(processor.graphics_state).to have_attributes(
        stroke_alpha: 0.5, fill_alpha: 0.25, blend_mode: :Multiply,
        dash_pattern: [[2, 1], 0], line_width: 3.0
      )
      expect(processor.warnings).to be_empty
    end

    it "gives sh a typed shading object, not a reference" do
      processor = recorder_class.new.process("/S sh", page: parsed_page)
      expect(processor.drawn.first.first).to be_a(Eikogram::Pdf::Model::Type::Shading)
      expect(processor.drawn.first.first.shading_type).to eq(2)
    end
  end

  context "with an indirect /Resources and indirect category dictionaries" do
    def parsed_page
      doc = Eikogram::Pdf::Document.new
      gs = doc.add({ Type: :ExtGState, CA: 0.5 })
      sh = doc.add({ ShadingType: 2, ColorSpace: :DeviceRGB, Coords: [0, 0, 1, 1] })
      shadings = doc.add({ S: sh.ref })
      res = doc.add({ ExtGState: { G: gs.ref }, Shading: shadings.ref })
      doc.pages.add[:Resources] = res.ref
      output = StringIO.new("".b)
      doc.write(io: output)
      Eikogram::Pdf::Document.new(io: StringIO.new(output.string)).pages.first
    end

    it "resolves the page's resources before looking up gs and sh" do
      processor = recorder_class.new.process("/G gs /S sh", page: parsed_page)
      expect(processor.warnings).to be_empty
      expect(processor.graphics_state.stroke_alpha).to eq(0.5)
      expect(processor.drawn.first.first).to be_a(Eikogram::Pdf::Model::Type::ShadingType2)
    end
  end
end
