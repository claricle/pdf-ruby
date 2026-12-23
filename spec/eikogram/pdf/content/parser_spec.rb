# frozen_string_literal: true

require "spec_helper"

RSpec.describe Eikogram::Pdf::Content::Parser do
  def parser_for(source, limit: 3)
    config = Eikogram::Pdf::Configuration.new("parser.max_nesting_depth" => limit)
    described_class.parse(source, config: config)
  end

  it "rejects 10_000-deep arrays with a positioned parse error" do
    source = "#{'[' * 10_000}#{']' * 10_000} TJ"
    expect { described_class.parse(source).each_invocation.to_a }
      .to raise_error(Eikogram::Pdf::ParseError, /nesting depth/) { |error|
        expect(error.source_position).to eq(101)
      }
  end

  it "rejects 10_000-deep dictionaries with a positioned parse error" do
    source = "#{'<< /A ' * 10_000}#{'>>' * 10_000} BDC"
    expect { described_class.parse(source).each_invocation.to_a }
      .to raise_error(Eikogram::Pdf::ParseError, /nesting depth/) { |error|
        expect(error.source_position).to eq(602)
      }
  end

  it "accepts mixed containers at the configured limit" do
    list = parser_for("[<< /A [] >>] TJ").each_invocation.to_a
    expect(list.first.last).to eq([[{ A: [] }]])
  end

  it "counts arrays and dictionaries toward the same limit" do
    expect { parser_for("[<< /A [[]] >>] TJ").each_invocation.to_a }
      .to raise_error(Eikogram::Pdf::ParseError, /nesting depth/)
  end

  it "bounds nested inline image header values" do
    expect { parser_for("BI /D [[[]]] ID x EI", limit: 2).each_invocation.to_a }
      .to raise_error(Eikogram::Pdf::ParseError, /nesting depth/)
  end

  it "does not accumulate depth across siblings or invocations" do
    list = parser_for("[[] []] TJ [] TJ", limit: 2).each_invocation.to_a
    expect(list.map(&:last)).to eq([[[[], []]], [[]]])
  end

  it "restores depth after a nesting error" do
    parser = parser_for("[[ [] TJ", limit: 1)
    expect { parser.each_invocation.to_a }.to raise_error(Eikogram::Pdf::ParseError, /nesting depth/)
    expect(parser.each_invocation.to_a.first.last).to eq([[]])
  end

  it "reports a dictionary cut off after a key as unterminated" do
    expect { described_class.parse("/P << /MCID").each_invocation.to_a }
      .to raise_error(Eikogram::Pdf::SyntaxError, /unterminated dict/)
  end

  it "returns the partial header of an inline image cut off after a key" do
    list = described_class.parse("BI /W 2 /H").each_invocation.to_a
    expect(list.first.last.first.header).to eq(Width: 2, Height: nil)
  end

  it "restores depth after a syntax error" do
    parser = parser_for("<< 1 [] TJ", limit: 1)
    expect { parser.each_invocation.to_a }.to raise_error(Eikogram::Pdf::SyntaxError)
    expect(parser.each_invocation.to_a.first.last).to eq([[]])
  end
end
