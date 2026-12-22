# frozen_string_literal: true

require "spec_helper"

RSpec.describe Eikogram::Pdf::Model::Type::NameMap do
  let(:map_class) do
    Class.new(Eikogram::Pdf::Model::Cos::Dictionary) do
      include Eikogram::Pdf::Model::Type::NameMap
    end
  end

  it "looks up by Symbol or String and adds under a Symbol" do
    map = map_class.new
    key = map.add("F1", { Subtype: :Image })
    expect(key).to eq(:F1)
    expect(map[:F1]).not_to be_nil
    expect(map["F1"]).not_to be_nil
    expect(map.names).to eq([:F1])
  end

  it "enumerates entries" do
    map = map_class.new
    map.add(:A, 1)
    map.add(:B, 2)
    expect(map.each_entry.to_a).to eq([[:A, 1], [:B, 2]])
  end

  it "returns nil for unknown names" do
    expect(map_class.new[:missing]).to be_nil
  end

  it "mixes into every resource-map type" do
    [
      Eikogram::Pdf::Model::Type::ColorSpaceMap, Eikogram::Pdf::Model::Type::ColorantsDict,
      Eikogram::Pdf::Model::Type::DestsMap, Eikogram::Pdf::Model::Type::XObjectMap,
      Eikogram::Pdf::Model::Type::PatternMap, Eikogram::Pdf::Model::Type::ShadingMap,
      Eikogram::Pdf::Model::Type::GraphicsStateParameterMap,
      Eikogram::Pdf::Model::Type::RoleMap, Eikogram::Pdf::Model::Type::RoleMapNS,
      Eikogram::Pdf::Model::Type::ClassMap, Eikogram::Pdf::Model::Type::Solidities,
      Eikogram::Pdf::Model::Type::VRIMap, Eikogram::Pdf::Model::Type::SubjectDN,
      Eikogram::Pdf::Model::Type::Extensions, Eikogram::Pdf::Model::Type::CryptFilterMap,
      Eikogram::Pdf::Model::Type::CryptFilterPublicKeyMap,
      Eikogram::Pdf::Model::Type::CharProcMap
    ].each do |klass|
      expect(klass.ancestors).to include(described_class), klass.name
    end
  end
end
