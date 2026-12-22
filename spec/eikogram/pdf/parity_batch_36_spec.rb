# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Parity batch 36 final tail types" do
  let(:doc) { Eikogram::Pdf::Document.new }

  let(:registry) { Eikogram::Pdf::Model::Type.arlington_registry }

  it "registers every class from the final tail" do
    klasses = {
      Eikogram::Pdf::Model::Type::EncryptedPayload => "EncryptedPayload",
      Eikogram::Pdf::Model::Type::Permissions => "Permissions",
      Eikogram::Pdf::Model::Type::FDDict => "FDDict",
      Eikogram::Pdf::Model::Type::StreamDict => "Stream",
      Eikogram::Pdf::Model::Type::DictionaryOfDictionaries => "DictionaryOfDictionaries",
      Eikogram::Pdf::Model::Type::DictionaryOfFunctions => "DictionaryOfFunctions",
      Eikogram::Pdf::Model::Type::LinearizationParameterDict => "LinearizationParameterDict",
      Eikogram::Pdf::Model::Type::FixedPrint => "FixedPrint",
      Eikogram::Pdf::Model::Type::FloatingWindowParameters => "FloatingWindowParameters",
      Eikogram::Pdf::Model::Type::FontFileType1 => "FontFileType1",
    }
    klasses.each do |klass, tsv|
      expect(registry[tsv]).to eq(klass), tsv
    end
  end

  it "registers the remaining misc tail" do
    klasses = {
      Eikogram::Pdf::Model::Type::Mac => "Mac",
      Eikogram::Pdf::Model::Type::MicrosoftWindowsLaunchParam => "MicrosoftWindowsLaunchParam",
      Eikogram::Pdf::Model::Type::MinimumBitDepth => "MinimumBitDepth",
      Eikogram::Pdf::Model::Type::MinimumScreenSize => "MinimumScreenSize",
      Eikogram::Pdf::Model::Type::NavNode => "NavNode",
      Eikogram::Pdf::Model::Type::Navigator => "Navigator",
      Eikogram::Pdf::Model::Type::PaperMetaData => "PaperMetaData",
      Eikogram::Pdf::Model::Type::SlideShow => "SlideShow",
      Eikogram::Pdf::Model::Type::Solidities => "Solidities",
      Eikogram::Pdf::Model::Type::SourceInformation => "SourceInformation",
      Eikogram::Pdf::Model::Type::SpectralData => "SpectralData",
      Eikogram::Pdf::Model::Type::ViewParams => "ViewParams",
      Eikogram::Pdf::Model::Type::DPMMetadataStream => "DPM",
      Eikogram::Pdf::Model::Type::Data => "Data",
      Eikogram::Pdf::Model::Type::BeadFirst => "BeadFirst",
      Eikogram::Pdf::Model::Type::ThreeDViewAddEntries => "3DViewAddEntries",
      Eikogram::Pdf::Model::Type::MovieActivation => "MovieActivation",
      Eikogram::Pdf::Model::Type::AppearancePrinterMarkDict => "AppearancePrinterMark",
      Eikogram::Pdf::Model::Type::OptContentUsage => "OptContentUsage",
      Eikogram::Pdf::Model::Type::CMapStream => "CMapStream",
      Eikogram::Pdf::Model::Type::ExDataProjection => "ExDataProjection",
    }
    klasses.each do |klass, tsv|
      expect(registry[tsv]).to eq(klass), tsv
    end
  end

  it "exposes linearization and stream-base parameters" do
    lin = doc.add({ Linearized: 1.0, L: 4096, H: [120, 240], O: 360,
                    E: 3600, N: 8, T: 3800 },
                  type: Eikogram::Pdf::Model::Type::LinearizationParameterDict)
    expect(lin.file_length).to eq(4096)
    expect(lin.page_count).to eq(8)
    expect(lin.first_page_offset).to eq([120, 240])

    stream = doc.add({ Length: 128, Filter: :FlateDecode },
                     type: Eikogram::Pdf::Model::Type::StreamDict)
    expect(stream.length).to eq(128)
    expect(stream.filter).to eq(:FlateDecode)
    expect(stream.class.field(:FDecodeParms).arlington).not_to be_nil
  end

  it "exposes media criteria and floating windows" do
    bits = doc.add({ V: 16 }, type: Eikogram::Pdf::Model::Type::MinimumBitDepth)
    expect(bits.value).to eq(16)

    screen = doc.add({ V: [640, 480] }, type: Eikogram::Pdf::Model::Type::MinimumScreenSize)
    expect(screen.value).to eq([640, 480])

    win = doc.add({ D: true, RT: :Fixed, O: true, UC: true },
                  type: Eikogram::Pdf::Model::Type::FloatingWindowParameters)
    expect(win).to be_has_close_button
    expect(win).to be_ui_constrained
    expect(win).not_to be_resizable
  end

  it "exposes launch, navigator, and slideshow parameters" do
    win = doc.add({ F: "report.docx", O: "open", P: "/print" },
                  type: Eikogram::Pdf::Model::Type::MicrosoftWindowsLaunchParam)
    expect(win.file).to eq("report.docx")
    expect(win.operation).to eq("open")

    nav = doc.add({ Type: :NavNode, NA: :NextInThread, Next: {} },
                  type: Eikogram::Pdf::Model::Type::NavNode)
    expect(nav.next_action).to eq(:NextInThread)

    slide = doc.add({ Type: :SlideShow, StartResource: :S1 },
                    type: Eikogram::Pdf::Model::Type::SlideShow)
    expect(slide.start_resource).to eq(:S1)
  end

  it "exposes device-n and provenance leftovers" do
    solids = doc.add({ Cyan: 0.8, Gold: 0.9 },
                     type: Eikogram::Pdf::Model::Type::Solidities)
    expect(solids[:Gold]).to eq(0.9)
    expect(solids.colorant_names).to include(:Cyan)

    src = doc.add({ AU: "Editor", E: "Eikogram::Pdf" },
                  type: Eikogram::Pdf::Model::Type::SourceInformation)
    expect(src.author).to eq("Editor")
    expect(src.class.field(:TS).arlington).not_to be_nil

    data = doc.add({ LastModified: "D:20240101000000Z", Private: {} },
                   type: Eikogram::Pdf::Model::Type::Data)
    expect(data.private_data).not_to be_nil
  end

  it "exposes movie activation and usage wrappers" do
    activation = doc.add({ Start: 0, Rate: 1.5, ShowControls: false,
                           FWScale: [0.5, 0.5] },
                         type: Eikogram::Pdf::Model::Type::MovieActivation)
    expect(activation.rate).to eq(1.5)
    expect(activation.class.field(:Synchronous).arlington).not_to be_nil

    usage = doc.add({ CreatorInfo: { Creator: "Eikogram::Pdf", Subtype: :Artwork } },
                    type: Eikogram::Pdf::Model::Type::OptContentUsage)
    expect(usage.creator_info).not_to be_nil
    expect(usage.class.field(:PageElement).arlington).not_to be_nil
  end
end
