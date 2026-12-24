# frozen_string_literal: true

require "spec_helper"
require "stringio"

RSpec.describe Eikogram::Pdf::Content::Operator do
  it "registers every PDF content operator" do
    expected = %w[
      q Q cm BT ET
      m l c v y h re n
      S s f F f* B B* b b*
      Tc Tw Tz TL Tf Tr Ts
      Td TD Tm T*
      Tj TJ ' "
      g G rg RG k K cs CS sc SC scn SCN
      w J j M d ri i gs
      BMC BDC EMC MP DP
    ]
    missing = expected.reject { |n| described_class[n] }
    expect(missing).to eq([]), "missing operators: #{missing.inspect}"
  end

  it "yields subclasses of Base for every entry" do
    described_class.registry.each do |name, klass|
      expect(klass < Eikogram::Pdf::Content::Operator::Base).to be(true), "#{name} -> #{klass} not Base"
    end
  end
end

RSpec.describe "operator serialization" do
  let(:s) { Eikogram::Pdf::Serializer.new }

  def serialize(op_name, *operands)
    op = Eikogram::Pdf::Content::Operator[op_name]
    op.serialize(s, *operands)
  end

  it "serialises NoArg operators as just the keyword + newline" do
    expect(serialize("q")).to eq("q\n")
    expect(serialize("BT")).to eq("BT\n")
  end

  it "serialises operand operators" do
    expect(serialize("m", 100, 200)).to eq("100 200 m\n")
    expect(serialize("Tf", :F1, 12)).to eq("/F1 12 Tf\n")
    expect(serialize("rg", 1.0, 0.0, 0.5)).to eq("1 0 0.5 rg\n")
  end

  it "serialises cm with 6 numbers" do
    expect(serialize("cm", 1, 0, 0, 1, 50, 50)).to eq("1 0 0 1 50 50 cm\n")
  end

  it "serialises re (rectangle)" do
    expect(serialize("re", 10, 20, 100, 200)).to eq("10 20 100 200 re\n")
  end

  it "serialises TJ with an array" do
    # Strings inside TJ are PDF text strings — they're wrapped in (...)
    # by the serializer, just like top-level strings.
    expect(serialize("TJ", ["He".b, -50, "llo".b])).to eq("[(He) -50 (llo)] TJ\n")
  end
end

RSpec.describe "operator invoke hooks" do
  let(:processor) { Eikogram::Pdf::Content::Processor.new }

  it "q/Q push and pop the graphics state" do
    initial = processor.graphics_state
    Eikogram::Pdf::Content::Operator::SaveGraphicsState.invoke(processor)
    Eikogram::Pdf::Content::Operator::LineWidth.invoke(processor, 5.0)
    expect(processor.graphics_state.line_width).to eq(5.0)
    Eikogram::Pdf::Content::Operator::RestoreGraphicsState.invoke(processor)
    expect(processor.graphics_state.line_width).to eq(1.0)
    expect(processor.graphics_state).to be(initial)
  end

  it "Tf updates the font in TextState" do
    Eikogram::Pdf::Content::Operator::Font.invoke(processor, :F1, 12.0)
    ts = processor.graphics_state.text_state
    expect(ts.font_name).to eq(:F1)
    expect(ts.font_size).to eq(12.0)
  end

  it "cm composes with the existing CTM" do
    Eikogram::Pdf::Content::Operator::ConcatMatrix.invoke(processor, 2, 0, 0, 2, 10, 10)
    expect(processor.graphics_state.ctm.transform_point(0, 0)).to eq([10.0, 10.0])
  end

  it "BT resets text + line matrices" do
    Eikogram::Pdf::Content::Operator::BeginText.invoke(processor)
    expect(processor.graphics_state.text_state.text_matrix).to be_identity
  end

  it "g/G set fill/stroke gray color" do
    Eikogram::Pdf::Content::Operator::FillGray.invoke(processor, 0.5)
    expect(processor.graphics_state.fill_color).to eq([:gray, 0.5])
    Eikogram::Pdf::Content::Operator::StrokeGray.invoke(processor, 0.25)
    expect(processor.graphics_state.stroke_color).to eq([:gray, 0.25])
  end

  it "BMC/EMC dispatch to hooks" do
    expect { Eikogram::Pdf::Content::Operator::BeginMarkedContent.invoke(processor, :Figure) }.not_to raise_error
    expect { Eikogram::Pdf::Content::Operator::EndMarkedContent.invoke(processor) }.not_to raise_error
  end
end

RSpec.describe "shading, XObject, compatibility and Type 3 operators" do
  let(:processor) { Eikogram::Pdf::Content::Processor.new }
  let(:serializer) { Eikogram::Pdf::Serializer.new }

  [
    ["sh", [:Sh1], :paint_shading, [:Sh1], "/Sh1 sh\n"],
    ["Do", [:Fm1], :paint_xobject, [:Fm1], "/Fm1 Do\n"],
    ["BX", [], :begin_compatibility, [], "BX\n"],
    ["EX", [], :end_compatibility, [], "EX\n"],
    ["d0", [500, 0], :glyph_width, [500, 0], "500 0 d0\n"],
    ["d1", [500, 0, 0, -10, 400, 700], :glyph_width,
     [500, 0, [0, -10, 400, 700]], "500 0 0 -10 400 700 d1\n"],
  ].each do |name, operands, hook, arguments, serialized|
    it "registers, serializes and invokes #{name}" do
      operator = Eikogram::Pdf::Content::Operator[name]
      expect(operator).to be < Eikogram::Pdf::Content::Operator::Base
      expect(operator.serialize(serializer, *operands)).to eq(serialized)
      allow(processor).to receive(hook)
      operator.invoke(processor, *operands)
      expected_arguments = arguments.empty? ? [no_args] : arguments
      expect(processor).to have_received(hook).with(*expected_arguments)
    end
  end
end
