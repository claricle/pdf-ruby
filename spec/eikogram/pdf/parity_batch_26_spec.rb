# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Parity batch 26 font/signature mappings" do
  let(:doc) { Eikogram::Pdf::Document.new }

  describe "font family" do
    it "registers all font classes under their TSVs" do
      registry = Eikogram::Pdf::Model::Type.arlington_registry
      {
        Eikogram::Pdf::Model::Type::FontFile => "FontFile",
        Eikogram::Pdf::Model::Type::FontFile2 => "FontFile2",
        Eikogram::Pdf::Model::Type::FontCIDType0 => "FontCIDType0",
        Eikogram::Pdf::Model::Type::FontCIDType2 => "FontCIDType2",
        Eikogram::Pdf::Model::Type::FontDescriptorCIDType0 => "FontDescriptorCIDType0",
        Eikogram::Pdf::Model::Type::FontDescriptorCIDType2 => "FontDescriptorCIDType2",
        Eikogram::Pdf::Model::Type::FontMultipleMaster => "FontMultipleMaster",
        Eikogram::Pdf::Model::Type::CharProcMap => "CharProcMap",
        Eikogram::Pdf::Model::Type::FontEncoding => "Encoding",
        Eikogram::Pdf::Model::Type::ToUnicodeCMapStream => "ToUnicodeCMapStream",
        Eikogram::Pdf::Model::Type::CIDFontDescriptorMetrics => "CIDFontDescriptorMetrics",
      }.each do |klass, tsv|
        expect(registry[tsv]).to eq(klass), tsv
      end
    end

    it "materializes stream-length and CIDSystemInfo metadata" do
      ff = doc.add({ Length1: 1234, Length2: 0 }, type: Eikogram::Pdf::Model::Type::FontFile)
      expect(ff.class.field(:Length1).arlington).not_to be_nil
      expect(ff.class.field(:Length3).arlington).not_to be_nil

      cid = doc.add({ CIDSystemInfo: { Registry: "Adobe" } },
                    type: Eikogram::Pdf::Model::Type::FontCIDType0)
      expect(cid.class.field(:CIDSystemInfo).arlington).not_to be_nil
      expect(cid.class.field(:CIDToGIDMap).arlington).not_to be_nil
    end

    it "maps FontEncoding to the Encoding TSV" do
      enc = doc.add({ BaseEncoding: :WinAnsiEncoding,
                      Differences: [23, :adieresis] },
                    type: Eikogram::Pdf::Model::Type::FontEncoding)
      expect(enc.class.field(:BaseEncoding).arlington).not_to be_nil
      expect(enc.class.field(:Differences).arlington).not_to be_nil
    end
  end

  describe "signature family" do
    it "registers all signature classes under their TSVs" do
      registry = Eikogram::Pdf::Model::Type.arlington_registry
      {
        Eikogram::Pdf::Model::Type::Signature => "Signature",
        Eikogram::Pdf::Model::Type::SigFieldLock => "SigFieldLock",
        Eikogram::Pdf::Model::Type::SigFieldSeedValue => "SigFieldSeedValue",
        Eikogram::Pdf::Model::Type::SignatureBuildDataDict => "SignatureBuildDataDict",
        Eikogram::Pdf::Model::Type::SignatureBuildDataAppDict => "SignatureBuildDataAppDict",
        Eikogram::Pdf::Model::Type::SignatureBuildDataSigQDict => "SignatureBuildDataSigQDict",
        Eikogram::Pdf::Model::Type::SignatureReferenceDocMDP => "SignatureReferenceDocMDP",
        Eikogram::Pdf::Model::Type::SignatureReferenceIdentity => "SignatureReferenceIdentity",
        Eikogram::Pdf::Model::Type::SignatureReferenceUR => "SignatureReferenceUR",
        Eikogram::Pdf::Model::Type::SignatureReferenceFieldMDP => "SignatureReferenceFieldMDP",
        Eikogram::Pdf::Model::Type::DocMDPTransformParameters => "DocMDPTransformParameters",
        Eikogram::Pdf::Model::Type::FieldMDPTransformParameters => "FieldMDPTransformParameters",
        Eikogram::Pdf::Model::Type::MDPDict => "MDPDict",
      }.each do |klass, tsv|
        expect(registry[tsv]).to eq(klass), tsv
      end
    end

    it "materializes seed-value and lock metadata" do
      sv = doc.add({ Filter: "Adobe.PPKLite", Reason: "Approval" },
                   type: Eikogram::Pdf::Model::Type::SigFieldSeedValue)
      expect(sv.class.field(:Reasons).arlington).not_to be_nil
      expect(sv.class.field(:LegalAttestation).arlington).not_to be_nil

      lock = doc.add({ Action: :All }, type: Eikogram::Pdf::Model::Type::SigFieldLock)
      expect(lock.class.field(:Action).arlington).not_to be_nil
      expect(lock.class.field(:Fields).arlington).not_to be_nil
    end

    it "keeps byte_range validation working with wrapped arrays" do
      sig = doc.add({ Type: :Sig, Filter: "Adobe.PPKLite",
                      ByteRange: [0, 100, 200, 50] },
                    type: Eikogram::Pdf::Model::Type::Signature)
      expect(sig).to be_has_byte_range
    end
  end
end
