# frozen_string_literal: true

require "spec_helper"

RSpec.describe Eikogram::Pdf::Content::Processor, "#process" do
  it "preserves the unknown operator name, operands and byte offset" do
    source = "% comment\n42 /Private [(text) 3] privateOp 2 w"
    invocations = Eikogram::Pdf::Content::Parser.parse(source).each_invocation.to_a
    operator, operands = invocations.first

    expect(operator).to be_a(Eikogram::Pdf::Content::Operator::Unknown)
    expect(operator.name).to eq("privateOp")
    expect(operator.operands).to eq([42, :Private, ["text", 3]])
    expect(operands).to eq(operator.operands)
    expect(operator.offset).to eq(source.index("privateOp"))
    expect(invocations.last.last).to eq([2])
  end

  it "returns one typed warning and continues walking the drawing" do
    processor = described_class.new
    source = "0 0 m 42 privateOp 10 20 l S 3 w"
    allow(processor).to receive(:path_move_to)
    allow(processor).to receive(:path_line_to)
    allow(processor).to receive(:paint_path)

    result = processor.process(source, page: 7)

    expect(processor).to have_received(:path_move_to).with(0, 0).ordered
    expect(processor).to have_received(:path_line_to).with(10, 20).ordered
    expect(processor).to have_received(:paint_path)
      .with(fill: false, stroke: true, close: false, rule: :nonzero).ordered
    expect(result).to be(processor)
    expect(result.warnings.length).to eq(1)
    warning = result.warnings.first
    expect(warning).to be_a(described_class::UnsupportedOperator)
    expect(warning.operator).to eq("privateOp")
    expect(warning.page).to eq(7)
    expect(warning.offset).to eq(source.index("privateOp"))
    expect(result.graphics_state.line_width).to eq(3)
  end

  it "allows absent page context and an operator without operands" do
    result = described_class.new.process("privateOp")

    expect(result.warnings.first.page).to be_nil
    expect(result.warnings.first.offset).to eq(0)
  end

  it "accumulates distinct warnings across streams with their page context" do
    processor = described_class.new
    processor.process("1 firstPrivate secondPrivate", page: 1)
    processor.process("2 thirdPrivate", page: 2)

    expect(processor.warnings.map(&:operator)).to eq(%w[firstPrivate secondPrivate thirdPrivate])
    expect(processor.warnings.map(&:page)).to eq([1, 1, 2])
    expect(processor.warnings.map(&:offset)).to eq([2, 15, 2])
  end

  it "does not warn for supported operators" do
    expect(described_class.new.process("q 2 w Q").warnings).to be_empty
  end
end
