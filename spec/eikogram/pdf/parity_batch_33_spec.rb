# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Parity batch 33 xobject/font/softmask types" do
  let(:doc) { Eikogram::Pdf::Document.new }

  it "registers all new classes under their TSVs" do
    klasses = {
      Eikogram::Pdf::Model::Type::XObjectFormPS => "XObjectFormPS",
      Eikogram::Pdf::Model::Type::XObjectFormPSpassthrough => "XObjectFormPSpassthrough",
      Eikogram::Pdf::Model::Type::XObjectFormPrinterMark => "XObjectFormPrinterMark",
      Eikogram::Pdf::Model::Type::XObjectFormTrapNet => "XObjectFormTrapNet",
      Eikogram::Pdf::Model::Type::XObjectMap => "XObjectMap",
      Eikogram::Pdf::Model::Type::XObjectImageMask => "XObjectImageMask",
      Eikogram::Pdf::Model::Type::XObjectImageSoftMask => "XObjectImageSoftMask",
      Eikogram::Pdf::Model::Type::FontFile3Type1 => "FontFile3Type1",
      Eikogram::Pdf::Model::Type::FontFile3CIDType0 => "FontFile3CIDType0",
      Eikogram::Pdf::Model::Type::FontFile3OpenType => "FontFile3OpenType",
      Eikogram::Pdf::Model::Type::FontDescriptorTrueType => "FontDescriptorTrueType",
      Eikogram::Pdf::Model::Type::FontDescriptorType3 => "FontDescriptorType3",
      Eikogram::Pdf::Model::Type::SoftMaskAlpha => "SoftMaskAlpha",
      Eikogram::Pdf::Model::Type::SoftMaskLuminosity => "SoftMaskLuminosity",
      Eikogram::Pdf::Model::Type::GraphicsStateParameterMap => "GraphicsStateParameterMap",
      Eikogram::Pdf::Model::Type::GroupAttributes => "GroupAttributes",
    }
    registry = Eikogram::Pdf::Model::Type.arlington_registry
    klasses.each do |klass, tsv|
      expect(registry[tsv]).to eq(klass), tsv
    end
  end

  describe "XObject form variants" do
    it "exposes PostScript XObject keys" do
      ps = doc.add({ Type: :XObject, Subtype: :PS, Level1: true },
                   type: Eikogram::Pdf::Model::Type::XObjectFormPS)
      expect(ps.level1).to be true

      passthrough = doc.add({ Type: :XObject, Subtype: :PS, Subtype2: :PS,
                              PS: "..." },
                            type: Eikogram::Pdf::Model::Type::XObjectFormPSpassthrough)
      expect(passthrough.postscript).not_to be_nil
      expect(passthrough.class.field(:Subtype2).arlington).not_to be_nil
    end

    it "exposes printer-mark and trap-net form keys" do
      mark = doc.add({ Type: :XObject, Subtype: :Form,
                       MarkStyle: :Single, Colorants: {} },
                     type: Eikogram::Pdf::Model::Type::XObjectFormPrinterMark)
      expect(mark.mark_style).to eq(:Single)
      expect(mark.class.field(:Colorants).arlington).not_to be_nil

      trap = doc.add({ Type: :XObject, Subtype: :Form, PCM: :DeviceCMYK,
                       TrapRegions: [0], TrapStyles: "xy" },
                     type: Eikogram::Pdf::Model::Type::XObjectFormTrapNet)
      expect(trap.pcm).to eq(:DeviceCMYK)
      expect(trap.trap_styles).to eq("xy")
      expect(trap.class.field(:SeparationColorNames).arlington).not_to be_nil
    end
  end

  describe "image variants" do
    it "classifies stencil decode inversion" do
      mask = doc.add({ Type: :XObject, Subtype: :Image, Width: 8,
                       Height: 8, ImageMask: true, Decode: [1, 0] },
                     type: Eikogram::Pdf::Model::Type::XObjectImageMask)
      expect(mask).to be_inverted

      normal = doc.add({ Type: :XObject, Subtype: :Image, Width: 8,
                         Height: 8, ImageMask: true, Decode: [0, 1] },
                       type: Eikogram::Pdf::Model::Type::XObjectImageMask)
      expect(normal).not_to be_inverted
    end

    it "exposes soft-mask image matte" do
      smask = doc.add({ Type: :XObject, Subtype: :Image, Width: 4,
                        Height: 4, ColorSpace: :DeviceGray,
                        Matte: [0.1, 0.2, 0.3] },
                      type: Eikogram::Pdf::Model::Type::XObjectImageSoftMask)
      expect(smask.matte).to eq([0.1, 0.2, 0.3])
      expect(smask.class.field(:Matte).arlington).not_to be_nil
    end

    it "adds and looks up XObjects via XObjectMap" do
      map = doc.add({}, type: Eikogram::Pdf::Model::Type::XObjectMap)
      map.add(:X1, { Type: :XObject, Subtype: :Image })
      expect(map[:X1]).not_to be_nil
      expect(map.names).to eq([:X1])
      expect(map.class.field(:*)).not_to be_nil
    end
  end

  describe "font file and descriptor variants" do
    it "maps the FontFile3 subtype split" do
      t1c = doc.add({ Subtype: :Type1C }, type: Eikogram::Pdf::Model::Type::FontFile3Type1)
      expect(t1c.class.field(:Subtype).arlington).not_to be_nil
      expect(t1c).to be_a(Eikogram::Pdf::Model::Type::FontFile3)

      cid = doc.add({ Subtype: :CIDFontType0C },
                    type: Eikogram::Pdf::Model::Type::FontFile3CIDType0)
      expect(cid.class.field(:Length1).arlington).not_to be_nil

      otf = doc.add({ Subtype: :OpenType },
                    type: Eikogram::Pdf::Model::Type::FontFile3OpenType)
      expect(otf.class.field(:Metadata).arlington).not_to be_nil
    end

    it "maps font descriptor variants" do
      tt = doc.add({ FontName: :Helvetica, Flags: 32,
                     FontFile2: { Length: 42 } },
                   type: Eikogram::Pdf::Model::Type::FontDescriptorTrueType)
      expect(tt.font_file2).not_to be_nil
      expect(tt.class.field(:FontFile3).arlington).not_to be_nil

      t3 = doc.add({ FontName: :F3, Flags: 4 },
                   type: Eikogram::Pdf::Model::Type::FontDescriptorType3)
      expect(t3.class.field(:FontFile2)).to be_nil
      expect(t3.class.field(:FontName).arlington).not_to be_nil
    end
  end

  describe "soft masks and groups" do
    it "classifies alpha vs luminosity" do
      alpha = doc.add({ Type: :Mask, S: :Alpha, G: { Group: true } },
                      type: Eikogram::Pdf::Model::Type::SoftMaskAlpha)
      expect(alpha).to be_alpha
      expect(alpha).not_to be_luminosity
      expect(alpha.group).not_to be_nil
      expect(alpha.class.field(:TR).arlington).not_to be_nil

      lumi = doc.add({ Type: :Mask, S: :Luminosity, BC: [0.5] },
                     type: Eikogram::Pdf::Model::Type::SoftMaskLuminosity)
      expect(lumi).to be_luminosity
      expect(lumi.backdrop_color).to eq([0.5])
    end

    it "maps ExtGState resources and transparency groups" do
      gs = doc.add({}, type: Eikogram::Pdf::Model::Type::GraphicsStateParameterMap)
      gs.add(:GS1, { CA: 0.5 })
      expect(gs[:GS1]).not_to be_nil
      expect(gs.class.field(:*)).not_to be_nil

      group = doc.add({ Type: :Group, S: :Transparency, I: true, K: false },
                      type: Eikogram::Pdf::Model::Type::GroupAttributes)
      expect(group).to be_transparency_group
      expect(group).to be_isolated
      expect(group).not_to be_knockout
    end
  end
end
