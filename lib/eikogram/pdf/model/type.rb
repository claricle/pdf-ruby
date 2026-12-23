# frozen_string_literal: true

module Eikogram
  module Pdf
    module Model
      # Semantic PDF types — one subclass per Arlington TSV. Each class
      # declares `arlington_object "Name"` and gets its field metadata
      # auto-loaded from the vendored TSVs at first access.
      #
      # The +arlington_registry+ maps TSV name -> Type subclass so other
      # Types' field-link resolution can find concrete classes.
      #
      # Adding a new PDF type = adding one subclass that calls
      # `arlington_object "TSVName"`. Open/closed: no switch edits.
      module Type
        # The TSV-name registry is CONTEXT: a per-Ractor table seeded from the
        # published global read-only table (a class-level ivar raises
        # Ractor::IsolationError in a worker Ractor).
        REGISTRY_KEY = :arlington_types
        private_constant :REGISTRY_KEY

        class << self
          # TSV name -> Type subclass, for this Ractor.
          def arlington_registry
            Eikogram::Pdf.context.registry(REGISTRY_KEY)
          end

          def register_arlington(name, klass)
            Eikogram::Pdf.context.register(REGISTRY_KEY, name, klass)
          end

          def lookup(name)
            arlington_registry[name]
          end

          # Force-load all autoloaded type classes so register_type and
          # register_subtype calls fire. Call this before parsing or
          # when iterating type_map. Idempotent per Ractor.
          def eager_load!
            return if Eikogram::Pdf.context.loaded?(REGISTRY_KEY)

            constants.each do |c|
              const_get(c)
            rescue NameError
              # Skip autoload targets that don't define a class yet.
            end
            Eikogram::Pdf.context.mark_loaded(REGISTRY_KEY)
          end
        end

        autoload :NameMap, "eikogram/pdf/model/type/name_map"

        # Base semantic types.
        autoload :FileTrailer, "eikogram/pdf/model/type/file_trailer"
        autoload :Catalog, "eikogram/pdf/model/type/catalog"
        autoload :Info, "eikogram/pdf/model/type/info"
        autoload :PageTreeNode, "eikogram/pdf/model/type/page_tree_node"
        autoload :PageTreeNodeRoot, "eikogram/pdf/model/type/page_tree_node_root"
        autoload :Page, "eikogram/pdf/model/type/page"
        autoload :Resources, "eikogram/pdf/model/type/resources"
        autoload :Metadata, "eikogram/pdf/model/type/metadata"
        autoload :ObjectStream, "eikogram/pdf/model/type/object_stream"
        autoload :XRefStream, "eikogram/pdf/model/type/xref_stream"
        autoload :GraphicsStateParameter, "eikogram/pdf/model/type/graphics_state_parameter"
        autoload :Names, "eikogram/pdf/model/type/names"
        autoload :Outline, "eikogram/pdf/model/type/outline"
        autoload :OutlineItem, "eikogram/pdf/model/type/outline_item"
        autoload :InteractiveForm, "eikogram/pdf/model/type/interactive_form"
        autoload :OutputIntent, "eikogram/pdf/model/type/output_intent"
        autoload :EncryptionStandard, "eikogram/pdf/model/type/encryption_standard"
        autoload :EncryptionPublicKey, "eikogram/pdf/model/type/encryption_public_key"
        autoload :OptionalContentGroup, "eikogram/pdf/model/type/optional_content_group"
        autoload :OptionalContentMembership, "eikogram/pdf/model/type/optional_content_membership"
        autoload :OptionalContentProperties, "eikogram/pdf/model/type/optional_content_properties"

        # Additional OCG / opt-content subclass dicts (one per file).
        autoload :OptContentCreatorInfo, "eikogram/pdf/model/type/opt_content_ext"
        autoload :OptContentExport, "eikogram/pdf/model/type/opt_content_ext"
        autoload :OptContentPrint, "eikogram/pdf/model/type/opt_content_ext"
        autoload :OptContentView, "eikogram/pdf/model/type/opt_content_ext"
        autoload :OptContentLanguage, "eikogram/pdf/model/type/opt_content_ext"
        autoload :OptContentUsageApplication, "eikogram/pdf/model/type/opt_content_ext"
        autoload :OptContentPageElement, "eikogram/pdf/model/type/opt_content_page_element"
        autoload :OptContentUser, "eikogram/pdf/model/type/opt_content_ext"
        autoload :OptContentZoom, "eikogram/pdf/model/type/opt_content_ext"

        autoload :FileSpecification, "eikogram/pdf/model/type/file_specification"
        autoload :FileSpecEF, "eikogram/pdf/model/type/file_spec_ef"
        autoload :FileSpecRF, "eikogram/pdf/model/type/file_spec_rf"
        autoload :EmbeddedFile, "eikogram/pdf/model/type/embedded_file"
        autoload :AFFileSpecification, "eikogram/pdf/model/type/af_file_specification"
        autoload :AFEmbeddedFile, "eikogram/pdf/model/type/af_embedded_file"
        autoload :StructTreeRoot, "eikogram/pdf/model/type/struct_tree_root"
        autoload :StructElem, "eikogram/pdf/model/type/struct_elem"

        # Additional base types (previously loaded via require in eikogram-pdf.rb;
        # now autoloaded per project rule).
        autoload :MarkInformation, "eikogram/pdf/model/type/mark_information"
        autoload :IconFit, "eikogram/pdf/model/type/icon_fit"
        autoload :PageLabel, "eikogram/pdf/model/type/page_label"
        autoload :BorderStyling, "eikogram/pdf/model/type/border_styling"
        autoload :BorderEffect, "eikogram/pdf/model/type/border_effect"
        autoload :LineEndingStyling, "eikogram/pdf/model/type/line_ending_styling"
        autoload :InteriorColor, "eikogram/pdf/model/type/interior_color"
        autoload :ObjectReference, "eikogram/pdf/model/type/object_reference"
        autoload :Namespace, "eikogram/pdf/model/type/namespace"
        autoload :SquareCircle, "eikogram/pdf/model/type/square_circle"
        autoload :VariableTextField, "eikogram/pdf/model/type/variable_text_field"
        autoload :DocumentSecurityStore, "eikogram/pdf/model/type/document_security_store"
        autoload :Measure, "eikogram/pdf/model/type/measure"
        autoload :GeospatialMeasure, "eikogram/pdf/model/type/measure"
        autoload :OptionalContentConfiguration, "eikogram/pdf/model/type/optional_content_config"
        autoload :MarkedContentReference, "eikogram/pdf/model/type/marked_content_reference"
        autoload :AppearanceGenerator, "eikogram/pdf/model/type/appearance_generator"
        autoload :Field, "eikogram/pdf/model/type/form_field"
        autoload :TextField, "eikogram/pdf/model/type/text_field"
        autoload :Button, "eikogram/pdf/model/type/button"
        autoload :CheckboxButton, "eikogram/pdf/model/type/button"
        autoload :PushButton, "eikogram/pdf/model/type/button"
        autoload :RadioButton, "eikogram/pdf/model/type/button"
        autoload :Choice, "eikogram/pdf/model/type/choice"
        autoload :SignatureField, "eikogram/pdf/model/type/signature_field"
        autoload :ViewerPreferences, "eikogram/pdf/model/type/viewer_preferences"
        autoload :FontMultipleMaster, "eikogram/pdf/model/type/font_multiple_master"
        autoload :CharProcMap, "eikogram/pdf/model/type/font_multiple_master"
        autoload :FontEncoding, "eikogram/pdf/model/type/font_encoding"
        autoload :CIDFontDescriptorMetrics, "eikogram/pdf/model/type/cid_font_descriptor_metrics"
        autoload :FontCIDType0, "eikogram/pdf/model/type/font_cid_type0"
        autoload :FontCIDType2, "eikogram/pdf/model/type/font_cid_type2"
        autoload :FontDescriptorCIDType0, "eikogram/pdf/model/type/font_descriptor_cid_type0"
        autoload :FontDescriptorCIDType2, "eikogram/pdf/model/type/font_descriptor_cid_type2"
        autoload :ToUnicodeCMapStream, "eikogram/pdf/model/type/to_unicode_cmap_stream"
        autoload :XObjectForm, "eikogram/pdf/model/type/xobject_form"
        autoload :XObjectFormPS, "eikogram/pdf/model/type/xobject_form"
        autoload :XObjectFormPSpassthrough, "eikogram/pdf/model/type/xobject_form"
        autoload :XObjectFormPrinterMark, "eikogram/pdf/model/type/xobject_form"
        autoload :XObjectFormTrapNet, "eikogram/pdf/model/type/xobject_form"
        autoload :XObjectMap, "eikogram/pdf/model/type/xobject_form"
        autoload :XObjectImageMask, "eikogram/pdf/model/type/xobject_image"
        autoload :XObjectImageSoftMask, "eikogram/pdf/model/type/xobject_image"
        autoload :FontFile3Type1, "eikogram/pdf/model/type/font_file3"
        autoload :FontFile3CIDType0, "eikogram/pdf/model/type/font_file3"
        autoload :FontFile3OpenType, "eikogram/pdf/model/type/font_file3"
        autoload :FontDescriptorTrueType, "eikogram/pdf/model/type/font_descriptor"
        autoload :FontDescriptorType3, "eikogram/pdf/model/type/font_descriptor"
        autoload :SoftMaskAlpha, "eikogram/pdf/model/type/soft_mask"
        autoload :SoftMaskLuminosity, "eikogram/pdf/model/type/soft_mask"
        autoload :GraphicsStateParameterMap, "eikogram/pdf/model/type/soft_mask"
        autoload :GroupAttributes, "eikogram/pdf/model/type/soft_mask"
        autoload :XObjectImage, "eikogram/pdf/model/type/xobject_image"

        # Function family (s8.9).
        autoload :Function, "eikogram/pdf/model/type/function"
        autoload :FunctionExponential, "eikogram/pdf/model/type/function_exponential"
        autoload :FunctionStitching, "eikogram/pdf/model/type/function_stitching"
        autoload :FunctionSampled, "eikogram/pdf/model/type/function_sampled"
        autoload :FunctionPostScript, "eikogram/pdf/model/type/function_postscript"

        # Halftone family (s8.7.4).
        autoload :Halftone, "eikogram/pdf/model/type/halftone"
        autoload :HalftoneType1, "eikogram/pdf/model/type/halftone_type1"
        autoload :HalftoneType5, "eikogram/pdf/model/type/halftone_type5"
        autoload :HalftoneType6, "eikogram/pdf/model/type/halftone_type6"
        autoload :HalftoneType10, "eikogram/pdf/model/type/halftone_type10"
        autoload :HalftoneType16, "eikogram/pdf/model/type/halftone_type16"

        # Media (s13.3-4). Legacy media types retained for round-trip.
        autoload :Movie, "eikogram/pdf/model/type/movie"
        autoload :Sound, "eikogram/pdf/model/type/sound"

        # Color space dicts (s8.6).
        autoload :CalGray, "eikogram/pdf/model/type/cal_gray"
        autoload :CalRGB, "eikogram/pdf/model/type/cal_rgb"
        autoload :Lab, "eikogram/pdf/model/type/lab"
        autoload :Indexed, "eikogram/pdf/model/type/indexed"
        autoload :Separation, "eikogram/pdf/model/type/separation"
        autoload :DeviceN, "eikogram/pdf/model/type/device_n"
        autoload :DeviceNMixingHints, "eikogram/pdf/model/type/device_n_mixing_hints"
        autoload :DeviceNProcess, "eikogram/pdf/model/type/device_n_process"
        autoload :ICCBasedColorSpace, "eikogram/pdf/model/type/icc_based_color_space"

        # Pattern family (s8.7).
        autoload :Pattern, "eikogram/pdf/model/type/pattern"
        autoload :PatternTiling, "eikogram/pdf/model/type/pattern_tiling"
        autoload :PatternShading, "eikogram/pdf/model/type/pattern_shading"
        autoload :PatternMap, "eikogram/pdf/model/type/pattern"

        # Shading family (s8.7.4).
        autoload :ShadingCommon, "eikogram/pdf/model/type/shading"
        autoload :Shading, "eikogram/pdf/model/type/shading"
        autoload :ShadingType1, "eikogram/pdf/model/type/shading"
        autoload :ShadingType2, "eikogram/pdf/model/type/shading"
        autoload :ShadingType3, "eikogram/pdf/model/type/shading"
        autoload :ShadingType4, "eikogram/pdf/model/type/shading"
        autoload :ShadingType5, "eikogram/pdf/model/type/shading"
        autoload :ShadingType6, "eikogram/pdf/model/type/shading"
        autoload :ShadingType7, "eikogram/pdf/model/type/shading"
        autoload :ShadingMap, "eikogram/pdf/model/type/shading"

        # Font family.
        autoload :Font, "eikogram/pdf/model/type/font"
        autoload :FontType1, "eikogram/pdf/model/type/font_type1"
        autoload :FontTrueType, "eikogram/pdf/model/type/font_true_type"
        autoload :FontType0, "eikogram/pdf/model/type/font_type0"
        autoload :FontType3, "eikogram/pdf/model/type/font_type3"
        autoload :CIDFont, "eikogram/pdf/model/type/cid_font"
        autoload :CIDSystemInfo, "eikogram/pdf/model/type/cid_system_info"
        autoload :CIDFontDescriptorMetrics, "eikogram/pdf/model/type/cid_font_descriptor_metrics"
        autoload :FontCIDType0, "eikogram/pdf/model/type/font_cid_type0"
        autoload :FontCIDType2, "eikogram/pdf/model/type/font_cid_type2"
        autoload :FontDescriptor, "eikogram/pdf/model/type/font_descriptor"
        autoload :FontDescriptorCIDType0, "eikogram/pdf/model/type/font_descriptor_cid_type0"
        autoload :FontDescriptorCIDType2, "eikogram/pdf/model/type/font_descriptor_cid_type2"
        autoload :FontMultipleMaster, "eikogram/pdf/model/type/font_multiple_master"
        autoload :CharProcMap, "eikogram/pdf/model/type/font_multiple_master"
        autoload :FontEncoding, "eikogram/pdf/model/type/font_encoding"
        autoload :ToUnicodeCMapStream, "eikogram/pdf/model/type/to_unicode_cmap_stream"
        autoload :FontFile, "eikogram/pdf/model/type/font_file"
        autoload :FontFile2, "eikogram/pdf/model/type/font_file2"
        autoload :FontFile3, "eikogram/pdf/model/type/font_file3"

        # Annotation family.
        autoload :Annotation, "eikogram/pdf/model/type/annotation"
        autoload :MarkupAnnotation, "eikogram/pdf/model/type/markup_annotation"
        autoload :WidgetAnnotation, "eikogram/pdf/model/type/widget_annotation"
        autoload :LinkAnnotation, "eikogram/pdf/model/type/link_annotation"
        autoload :TextAnnotation, "eikogram/pdf/model/type/text_annotation"
        autoload :FreeTextAnnotation, "eikogram/pdf/model/type/free_text_annotation"
        autoload :StampAnnotation, "eikogram/pdf/model/type/stamp_annotation"
        autoload :SquareAnnotation, "eikogram/pdf/model/type/square_annotation"
        autoload :CircleAnnotation, "eikogram/pdf/model/type/circle_annotation"
        autoload :LineAnnotation, "eikogram/pdf/model/type/line_annotation"
        autoload :PolygonAnnotation, "eikogram/pdf/model/type/polygon_annotation"
        autoload :PolylineAnnotation, "eikogram/pdf/model/type/polyline_annotation"
        autoload :InkAnnotation, "eikogram/pdf/model/type/ink_annotation"
        autoload :TextMarkupAnnotation, "eikogram/pdf/model/type/text_markup_annotation"
        autoload :HighlightAnnotation, "eikogram/pdf/model/type/highlight_annotation"
        autoload :UnderlineAnnotation, "eikogram/pdf/model/type/underline_annotation"
        autoload :SquigglyAnnotation, "eikogram/pdf/model/type/squiggly_annotation"
        autoload :StrikeOutAnnotation, "eikogram/pdf/model/type/strikeout_annotation"
        autoload :PopupAnnotation, "eikogram/pdf/model/type/popup_annotation"
        autoload :FileAttachmentAnnotation, "eikogram/pdf/model/type/file_attachment_annotation"
        autoload :CaretAnnotation, "eikogram/pdf/model/type/caret_annotation"
        autoload :RedactAnnotation, "eikogram/pdf/model/type/redact_annotation"
        autoload :WatermarkAnnotation, "eikogram/pdf/model/type/watermark_annotation"
        autoload :PrinterMarkAnnotation, "eikogram/pdf/model/type/printer_mark_annotation"
        autoload :PrinterMarkSubDict, "eikogram/pdf/model/type/transition"
        autoload :ScreenAnnotation, "eikogram/pdf/model/type/screen_annotation"
        autoload :SoundAnnotation, "eikogram/pdf/model/type/sound_annotation"
        autoload :ThreeDAnnotation, "eikogram/pdf/model/type/three_d_annotation"
        autoload :MovieAnnotation, "eikogram/pdf/model/type/movie_annotation"
        autoload :ProjectionAnnotation, "eikogram/pdf/model/type/projection_annotation"
        autoload :TrapNetworkAnnotation, "eikogram/pdf/model/type/trap_network_annotation"

        # Rich Media annotation family (s13.6).
        autoload :RichMediaAnnotation, "eikogram/pdf/model/type/rich_media_annotation"
        autoload :RichMediaActivation, "eikogram/pdf/model/type/rich_media_activation"
        autoload :RichMediaDeactivation, "eikogram/pdf/model/type/rich_media_deactivation"
        autoload :RichMediaConfiguration, "eikogram/pdf/model/type/rich_media_configuration"
        autoload :RichMediaInstance, "eikogram/pdf/model/type/rich_media_instance"
        autoload :RichMediaCommand, "eikogram/pdf/model/type/rich_media_command"
        autoload :RichMediaContent, "eikogram/pdf/model/type/rich_media_content"
        autoload :RichMediaCuePoint, "eikogram/pdf/model/type/rich_media_cue_point"
        autoload :RichMediaAnimation, "eikogram/pdf/model/type/rich_media_animation"
        autoload :RichMediaWindow, "eikogram/pdf/model/type/rich_media_window"
        autoload :RichMediaSettings, "eikogram/pdf/model/type/rich_media_settings"
        autoload :RichMediaPresentation, "eikogram/pdf/model/type/rich_media_presentation"

        # 3D family (s13.6).
        autoload :ThreeDStream, "eikogram/pdf/model/type/three_d_stream"
        autoload :ThreeDView, "eikogram/pdf/model/type/three_d_view"
        autoload :ThreeDAnimationStyle, "eikogram/pdf/model/type/three_d_animation_style"
        autoload :ThreeDBackground, "eikogram/pdf/model/type/three_d_background"
        autoload :ThreeDLightingScheme, "eikogram/pdf/model/type/three_d_lighting_scheme"
        autoload :ThreeDRenderMode, "eikogram/pdf/model/type/three_d_render_mode"
        autoload :ThreeDCrossSection, "eikogram/pdf/model/type/three_d_cross_section"
        autoload :ThreeDNode, "eikogram/pdf/model/type/three_d_node"
        autoload :ThreeDUnits, "eikogram/pdf/model/type/three_d_units"
        autoload :ThreeDReference, "eikogram/pdf/model/type/three_d_reference"
        autoload :ThreeDActivation, "eikogram/pdf/model/type/three_d_activation"

        # 3D Measure family (s13.6.4).
        autoload :ThreeDMeasure, "eikogram/pdf/model/type/three_d_measure"
        autoload :ThreeDMeasure3DC, "eikogram/pdf/model/type/three_d_measure_3dc"
        autoload :ThreeDMeasurePD3, "eikogram/pdf/model/type/three_d_measure_pd3"
        autoload :ThreeDMeasureLD3, "eikogram/pdf/model/type/three_d_measure_ld3"
        autoload :ThreeDMeasureRD3, "eikogram/pdf/model/type/three_d_measure_rd3"
        autoload :ThreeDMeasureAD3, "eikogram/pdf/model/type/three_d_measure_ad3"

        # Transition + 3D markup + geolocation.
        autoload :Transition, "eikogram/pdf/model/type/transition"
        autoload :ExData3DMarkup, "eikogram/pdf/model/type/transition"
        autoload :ExDataMarkupGeo, "eikogram/pdf/model/type/transition"

        # Appearance generators (one per file).
        autoload :GenericAppearance, "eikogram/pdf/model/type/generic_appearance"
        autoload :WidgetAppearance, "eikogram/pdf/model/type/widget_appearance"
        autoload :TextAppearance, "eikogram/pdf/model/type/text_appearance"
        autoload :LinkAppearance, "eikogram/pdf/model/type/link_appearance"

        # Action family (s12.6.4).
        autoload :Action, "eikogram/pdf/model/type/action"
        autoload :ActionGoTo, "eikogram/pdf/model/type/action_goto"
        autoload :ActionGoToR, "eikogram/pdf/model/type/action_go_to_r"
        autoload :ActionURI, "eikogram/pdf/model/type/action_uri"
        autoload :ActionJavaScript, "eikogram/pdf/model/type/action_java_script"
        autoload :ActionLaunch, "eikogram/pdf/model/type/action_launch"
        autoload :ActionSetOCGState, "eikogram/pdf/model/type/action_set_ocg_state"
        autoload :ActionHide, "eikogram/pdf/model/type/action_hide"
        autoload :ActionSubmitForm, "eikogram/pdf/model/type/action_submit_form"
        autoload :ActionResetForm, "eikogram/pdf/model/type/action_reset_form"
        autoload :ActionImportData, "eikogram/pdf/model/type/action_import_data"
        autoload :ActionTrans, "eikogram/pdf/model/type/action_trans"
        autoload :ActionNamed, "eikogram/pdf/model/type/action_named"
        autoload :ActionRendition, "eikogram/pdf/model/type/action_rendition"
        autoload :ActionMovie, "eikogram/pdf/model/type/action_movie"
        autoload :ActionSoundAction, "eikogram/pdf/model/type/action_sound_action"
        autoload :ActionSetState, "eikogram/pdf/model/type/action_set_state"
        autoload :ActionThread, "eikogram/pdf/model/type/action_thread"
        autoload :ActionGoTo3DView, "eikogram/pdf/model/type/action_go_to_3d_view"
        autoload :ActionGoToDp, "eikogram/pdf/model/type/action_go_to_dp"
        autoload :ActionRichMediaExecute, "eikogram/pdf/model/type/action_rich_media_execute"
        autoload :ActionGoToE, "eikogram/pdf/model/type/action_go_to_e"
        autoload :ActionNOP, "eikogram/pdf/model/type/action_nop"

        # Signature family (s12.8).
        autoload :Signature, "eikogram/pdf/model/type/signature"
        autoload :SigFieldLock, "eikogram/pdf/model/type/sig_field_lock"
        autoload :SigFieldSeedValue, "eikogram/pdf/model/type/sig_field_seed_value"
        autoload :DocMDPTransformParameters, "eikogram/pdf/model/type/doc_mdp_transform_parameters"

        # Appearance + Media (s12.5.5, s13.3).
        autoload :Appearance, "eikogram/pdf/model/type/appearance"
        autoload :AppearanceCharacteristics, "eikogram/pdf/model/type/appearance_characteristics"
        autoload :AppearanceTrapNet, "eikogram/pdf/model/type/appearance_trap_net"
        autoload :AppearanceTrapNetSubDict, "eikogram/pdf/model/type/appearance_trap_net"
        autoload :AppearanceSubDict, "eikogram/pdf/model/type/appearance_trap_net"
        autoload :MediaClip, "eikogram/pdf/model/type/media_clip"
        autoload :Rendition, "eikogram/pdf/model/type/rendition"
        autoload :RenditionMedia, "eikogram/pdf/model/type/rendition"
        autoload :RenditionSelector, "eikogram/pdf/model/type/rendition"
        autoload :RenditionMH, "eikogram/pdf/model/type/rendition"
        autoload :RenditionBE, "eikogram/pdf/model/type/rendition"
        autoload :MediaClipDataMHBE, "eikogram/pdf/model/type/media_clip"
        autoload :MediaClipSection, "eikogram/pdf/model/type/media_clip"
        autoload :MediaClipSectionMHBE, "eikogram/pdf/model/type/media_clip"
        autoload :MediaDuration, "eikogram/pdf/model/type/media_clip"
        autoload :MediaPermissions, "eikogram/pdf/model/type/media_clip"
        autoload :MediaPlayParameters, "eikogram/pdf/model/type/media_offset"
        autoload :MediaPlayParametersMH, "eikogram/pdf/model/type/media_offset"
        autoload :MediaPlayParametersBE, "eikogram/pdf/model/type/media_offset"
        autoload :MediaScreenParametersMHBE, "eikogram/pdf/model/type/media_offset"
        autoload :ExDataProjection, "eikogram/pdf/model/type/projection_annotation"
        autoload :AnnotationProjectionDict, "eikogram/pdf/model/type/projection_annotation"

        # Media offset / player / screen types.
        autoload :MediaOffsetTime, "eikogram/pdf/model/type/media_offset"
        autoload :MediaOffsetFrame, "eikogram/pdf/model/type/media_offset"
        autoload :MediaOffsetMarker, "eikogram/pdf/model/type/media_offset"
        autoload :MediaPlayerInfo, "eikogram/pdf/model/type/media_offset"
        autoload :MediaPlayers, "eikogram/pdf/model/type/media_offset"
        autoload :MediaScreenParameters, "eikogram/pdf/model/type/media_offset"
        autoload :MediaCriteria, "eikogram/pdf/model/type/media_offset"
        autoload :SoftwareIdentifier, "eikogram/pdf/model/type/software_identifier"

        # Misc small helpers (one per file).
        autoload :BorderArray, "eikogram/pdf/model/type/misc_helpers"
        autoload :LabRangeArray, "eikogram/pdf/model/type/misc_helpers"
        autoload :DestOutputProfileRef, "eikogram/pdf/model/type/misc_helpers"
        autoload :DestOutputProfile, "eikogram/pdf/model/type/misc_helpers"
        autoload :OutputIntentsContainer, "eikogram/pdf/model/type/misc_helpers"
        autoload :CMapStream, "eikogram/pdf/model/type/misc_helpers"
        autoload :GammaArray, "eikogram/pdf/model/type/misc_helpers"
        autoload :WhitepointArray, "eikogram/pdf/model/type/misc_helpers"
        autoload :TrailerIDArray, "eikogram/pdf/model/type/misc_helpers"
        autoload :VisibilityExpressionArray, "eikogram/pdf/model/type/misc_helpers"
        autoload :RelatedFilesArray, "eikogram/pdf/model/type/misc_helpers"
        autoload :RichMediaCommandArray, "eikogram/pdf/model/type/misc_helpers"
        autoload :URTransformParamArray, "eikogram/pdf/model/type/misc_helpers"
        autoload :URTransformParamAnnotsArray, "eikogram/pdf/model/type/misc_helpers"
        autoload :URTransformParamEFArray, "eikogram/pdf/model/type/misc_helpers"
        autoload :URTransformParamFormArray, "eikogram/pdf/model/type/misc_helpers"
        autoload :URTransformParamSignatureArray, "eikogram/pdf/model/type/misc_helpers"
        autoload :UniversalArray, "eikogram/pdf/model/type/misc_helpers"
        autoload :UniversalDictionary, "eikogram/pdf/model/type/misc_helpers"
        autoload :OOAdditionalStmsArray, "eikogram/pdf/model/type/misc_helpers"

        # Stream filter /DecodeParms dictionaries (s7.4).
        autoload :FlateDecodeParms, "eikogram/pdf/model/type/filter_decode_parms"
        autoload :LZWDecodeParms, "eikogram/pdf/model/type/filter_decode_parms"
        autoload :DCTDecodeParms, "eikogram/pdf/model/type/filter_decode_parms"
        autoload :CCITTFaxDecodeParms, "eikogram/pdf/model/type/filter_decode_parms"
        autoload :JBIG2DecodeParms, "eikogram/pdf/model/type/filter_decode_parms"
        autoload :CryptDecodeParms, "eikogram/pdf/model/type/filter_decode_parms"

        # Explicit destination arrays + maps (s12.3.2).
        autoload :Destination, "eikogram/pdf/model/type/destination"
        autoload :DestinationXYZ, "eikogram/pdf/model/type/destination"
        autoload :DestinationFit, "eikogram/pdf/model/type/destination"
        autoload :DestinationFitH, "eikogram/pdf/model/type/destination"
        autoload :DestinationFitR, "eikogram/pdf/model/type/destination"
        autoload :DestinationXYZStruct, "eikogram/pdf/model/type/destination"
        autoload :DestinationFitStruct, "eikogram/pdf/model/type/destination"
        autoload :DestinationFitHStruct, "eikogram/pdf/model/type/destination"
        autoload :DestinationFitRStruct, "eikogram/pdf/model/type/destination"
        autoload :DestinationDict, "eikogram/pdf/model/type/destination"
        autoload :DestsMap, "eikogram/pdf/model/type/destination"

        # Array-form color spaces + maps (s8.6).
        autoload :ColorSpace, "eikogram/pdf/model/type/color_space"
        autoload :CalGrayColorSpace, "eikogram/pdf/model/type/color_space"
        autoload :CalRGBColorSpace, "eikogram/pdf/model/type/color_space"
        autoload :LabColorSpace, "eikogram/pdf/model/type/color_space"
        autoload :DeviceGrayColorSpace, "eikogram/pdf/model/type/color_space"
        autoload :DeviceRGBColorSpace, "eikogram/pdf/model/type/color_space"
        autoload :DeviceCMYKColorSpace, "eikogram/pdf/model/type/color_space"
        autoload :ICCBasedColorSpaceArray, "eikogram/pdf/model/type/color_space"
        autoload :IndexedColorSpace, "eikogram/pdf/model/type/color_space"
        autoload :SeparationColorSpace, "eikogram/pdf/model/type/color_space"
        autoload :DeviceNColorSpace, "eikogram/pdf/model/type/color_space"
        autoload :PatternColorSpace, "eikogram/pdf/model/type/color_space"
        autoload :BlackpointArray, "eikogram/pdf/model/type/color_space"
        autoload :ColorSpaceMap, "eikogram/pdf/model/type/color_space"
        autoload :ColorantsDict, "eikogram/pdf/model/type/color_space"
        autoload :BoxStyle, "eikogram/pdf/model/type/color_space"

        # Crypt filter (s7.6.5).
        autoload :CryptFilter, "eikogram/pdf/model/type/crypt_filter"
        autoload :CryptFilterMap, "eikogram/pdf/model/type/crypt_filter"
        autoload :CryptFilterPublicKey, "eikogram/pdf/model/type/crypt_filter"
        autoload :CryptFilterPublicKeyMap, "eikogram/pdf/model/type/crypt_filter"

        # Signature build data.
        autoload :SignatureBuildPropDict, "eikogram/pdf/model/type/appearance_trap_net"
        autoload :SignatureBuildDataDict, "eikogram/pdf/model/type/signature_build"
        autoload :SignatureBuildDataAppDict, "eikogram/pdf/model/type/signature_build"
        autoload :SignatureBuildDataSigQDict, "eikogram/pdf/model/type/signature_build"
        autoload :SignatureReferenceDocMDP, "eikogram/pdf/model/type/signature_build"
        autoload :SignatureReferenceIdentity, "eikogram/pdf/model/type/signature_build"
        autoload :SignatureReferenceUR, "eikogram/pdf/model/type/signature_build"
        autoload :SignatureReferenceFieldMDP, "eikogram/pdf/model/type/signature_build"

        # Page box color info (s7.7.3.3).
        autoload :BoxColorInfo, "eikogram/pdf/model/type/box_color_info"
        autoload :BoxStyle, "eikogram/pdf/model/type/box_style"

        # Collection / Portfolio (s7.11.5).
        autoload :Collection, "eikogram/pdf/model/type/collection"
        autoload :CollectionSchema, "eikogram/pdf/model/type/collection_schema"
        autoload :CollectionSort, "eikogram/pdf/model/type/collection_sort"
        autoload :CollectionField, "eikogram/pdf/model/type/collection_field"
        autoload :CollectionItem, "eikogram/pdf/model/type/collection_item"
        autoload :CollectionColors, "eikogram/pdf/model/type/collection_colors"
        autoload :CollectionFolder, "eikogram/pdf/model/type/collection_folder"
        autoload :CollectionSplit, "eikogram/pdf/model/type/collection_split"
        autoload :CollectionSubitem, "eikogram/pdf/model/type/collection_subitem"

        # Signature transform parameters (s12.8.2).
        autoload :MDPDict, "eikogram/pdf/model/type/mdp_dict"
        autoload :FieldMDPTransformParameters, "eikogram/pdf/model/type/field_mdp_transform_parameters"
        autoload :URTransformParameters, "eikogram/pdf/model/type/ur_transform_parameters"

        # Embedded file params + misc globals.
        autoload :EmbeddedFileParameter, "eikogram/pdf/model/type/embedded_file_parameter"
        autoload :JBIG2Globals, "eikogram/pdf/model/type/jbig2_globals"
        autoload :URLAlias, "eikogram/pdf/model/type/url_alias"
        autoload :URIDict, "eikogram/pdf/model/type/uri_dict"

        autoload :Field, "eikogram/pdf/model/type/form_field"
        autoload :TextField, "eikogram/pdf/model/type/text_field"
        autoload :Button, "eikogram/pdf/model/type/button"
        autoload :CheckboxButton, "eikogram/pdf/model/type/button"
        autoload :PushButton, "eikogram/pdf/model/type/button"
        autoload :RadioButton, "eikogram/pdf/model/type/button"
        autoload :Choice, "eikogram/pdf/model/type/choice"
        autoload :SignatureField, "eikogram/pdf/model/type/signature_field"

        # Structure types (s14.7).
        autoload :StructureAttributes, "eikogram/pdf/model/type/structure_attributes"
        autoload :StructureElementKid, "eikogram/pdf/model/type/structure_element_kid"

        # Page-piece dictionary (s14.5).
        autoload :PagePieceInfo, "eikogram/pdf/model/type/page_piece_info"

        # PAdES validation-related information (ETSI EN 319 142-1).
        autoload :Vri, "eikogram/pdf/model/type/vri"

        # Page thumbnails (s12.3.4).
        autoload :Thumbnail, "eikogram/pdf/model/type/thumbnail"

        # Timespan (s12.7.11, PDF 1.5+).
        autoload :Timespan, "eikogram/pdf/model/type/timespan"

        # Viewport (s12.7.11, PDF 1.6+).
        autoload :Viewport, "eikogram/pdf/model/type/viewport"

        # User property (s14.7.5).
        autoload :UserProperty, "eikogram/pdf/model/type/user_property"

        # Threads/articles (s12.4).
        autoload :Thread, "eikogram/pdf/model/type/thread"
        autoload :Bead, "eikogram/pdf/model/type/bead"

        # Web Capture / spider (s14.10, PDF 1.3, deprecated 2.0).
        autoload :WebCaptureInfo, "eikogram/pdf/model/type/web_capture_page_set"
        autoload :WebCaptureCommand, "eikogram/pdf/model/type/web_capture_command"
        autoload :WebCaptureCommandSettings, "eikogram/pdf/model/type/web_capture_command_settings"
        autoload :WebCaptureImageSet, "eikogram/pdf/model/type/web_capture_image_set"
        autoload :WebCapturePageSet, "eikogram/pdf/model/type/web_capture_page_set"

        # Trapping (Adobe TechNote 5620).
        autoload :TrapRegion, "eikogram/pdf/model/type/trap_region"

        # Additional actions on the Catalog (s12.6.3.17).
        autoload :AddActionCatalog, "eikogram/pdf/model/type/add_action_catalog"

        # Alternate image (s8.9.5).
        autoload :AlternateImage, "eikogram/pdf/model/type/alternate_image"

        # Sound action (s12.6.4.11, deprecated 2.0).
        autoload :ActionSound, "eikogram/pdf/model/type/action_sound"

        # Document Security Store (ETSI EN 319 142-1 PAdES).
        autoload :Dss, "eikogram/pdf/model/type/dss"

        # Document Part hierarchy (ISO 16612-2 PDF/VT).
        autoload :DPartRoot, "eikogram/pdf/model/type/d_part"
        autoload :DPart, "eikogram/pdf/model/type/d_part"

        # Additional actions on page objects (s12.6.3.16).
        autoload :AddActionPageObject, "eikogram/pdf/model/type/add_action_page_object"

        # Additional actions on form fields / screen + widget annotations
        # (s12.6.3.17).
        autoload :AddActionFormField, "eikogram/pdf/model/type/add_action_form_field"
        autoload :AddActionScreenAnnotation, "eikogram/pdf/model/type/add_action_screen_annotation"
        autoload :AddActionWidgetAnnotation, "eikogram/pdf/model/type/add_action_widget_annotation"

        # Final misc tail (streams, launches, media criteria, provenance).
        autoload :EncryptedPayload, "eikogram/pdf/model/type/misc_extras"
        autoload :Permissions, "eikogram/pdf/model/type/misc_extras"
        autoload :FDDict, "eikogram/pdf/model/type/misc_extras"
        autoload :StreamDict, "eikogram/pdf/model/type/misc_extras"
        autoload :DictionaryOfDictionaries, "eikogram/pdf/model/type/misc_extras"
        autoload :DictionaryOfFunctions, "eikogram/pdf/model/type/misc_extras"
        autoload :LinearizationParameterDict, "eikogram/pdf/model/type/misc_extras"
        autoload :FixedPrint, "eikogram/pdf/model/type/misc_extras"
        autoload :FloatingWindowParameters, "eikogram/pdf/model/type/misc_extras"
        autoload :FontFileType1, "eikogram/pdf/model/type/misc_extras"
        autoload :Mac, "eikogram/pdf/model/type/misc_extras"
        autoload :MicrosoftWindowsLaunchParam, "eikogram/pdf/model/type/misc_extras"
        autoload :MinimumBitDepth, "eikogram/pdf/model/type/misc_extras"
        autoload :MinimumScreenSize, "eikogram/pdf/model/type/misc_extras"
        autoload :NavNode, "eikogram/pdf/model/type/misc_extras"
        autoload :Navigator, "eikogram/pdf/model/type/misc_extras"
        autoload :PaperMetaData, "eikogram/pdf/model/type/misc_extras"
        autoload :SlideShow, "eikogram/pdf/model/type/misc_extras"
        autoload :Solidities, "eikogram/pdf/model/type/misc_extras"
        autoload :SourceInformation, "eikogram/pdf/model/type/misc_extras"
        autoload :SpectralData, "eikogram/pdf/model/type/misc_extras"
        autoload :ViewParams, "eikogram/pdf/model/type/misc_extras"
        autoload :DPMMetadataStream, "eikogram/pdf/model/type/misc_extras"
        autoload :Data, "eikogram/pdf/model/type/misc_extras"
        autoload :BeadFirst, "eikogram/pdf/model/type/bead"
        autoload :ThreeDViewAddEntries, "eikogram/pdf/model/type/three_d_view"
        autoload :MovieActivation, "eikogram/pdf/model/type/movie"
        autoload :AppearancePrinterMarkDict, "eikogram/pdf/model/type/printer_mark_annotation"
        autoload :OptContentUsage, "eikogram/pdf/model/type/opt_content_ext"

        # Signature/certification extras + targets + extensions.
        autoload :CertSeedValue, "eikogram/pdf/model/type/signature_extras"
        autoload :SubjectDN, "eikogram/pdf/model/type/signature_extras"
        autoload :DocTimeStamp, "eikogram/pdf/model/type/signature_extras"
        autoload :TimeStampDict, "eikogram/pdf/model/type/signature_extras"
        autoload :AuthCode, "eikogram/pdf/model/type/signature_extras"
        autoload :LegalAttestation, "eikogram/pdf/model/type/signature_extras"
        autoload :VRIMap, "eikogram/pdf/model/type/signature_extras"
        autoload :AFEmbeddedFileParameter, "eikogram/pdf/model/type/signature_extras"
        autoload :AFFileSpecEF, "eikogram/pdf/model/type/signature_extras"
        autoload :Target, "eikogram/pdf/model/type/signature_extras"
        autoload :TargetEmbedded, "eikogram/pdf/model/type/signature_extras"
        autoload :DevExtensions, "eikogram/pdf/model/type/signature_extras"
        autoload :GTSmDevExtensions, "eikogram/pdf/model/type/signature_extras"
        autoload :ISODevExtensions, "eikogram/pdf/model/type/signature_extras"
        autoload :Extensions, "eikogram/pdf/model/type/signature_extras"
        autoload :GTSProcStepsGroup, "eikogram/pdf/model/type/signature_extras"
        autoload :AppleSupplementalText, "eikogram/pdf/model/type/signature_extras"

        # Geospatial support (s11.5) + number formats (s11.4).
        autoload :GeographicCoordinateSystem, "eikogram/pdf/model/type/geospatial"
        autoload :ProjectedCoordinateSystem, "eikogram/pdf/model/type/geospatial"
        autoload :PointData, "eikogram/pdf/model/type/geospatial"
        autoload :Projection, "eikogram/pdf/model/type/geospatial"
        autoload :NumberFormat, "eikogram/pdf/model/type/geospatial"

        # OPI proxy dictionaries (s14.11.6, deprecated 2.0).
        autoload :OPIVersion13Dict, "eikogram/pdf/model/type/opi"
        autoload :OPIVersion20Dict, "eikogram/pdf/model/type/opi"

        # RichMedia sizing/positioning (s13.6.9.5).
        autoload :RichMediaParams, "eikogram/pdf/model/type/rich_media_presentation"
        autoload :RichMediaHeight, "eikogram/pdf/model/type/rich_media_presentation"
        autoload :RichMediaWidth, "eikogram/pdf/model/type/rich_media_presentation"
        autoload :RichMediaPosition, "eikogram/pdf/model/type/rich_media_presentation"

        # Structure tree maps + references (s14.7, s14.8).
        autoload :RoleMap, "eikogram/pdf/model/type/structure_attributes"
        autoload :RoleMapNS, "eikogram/pdf/model/type/structure_attributes"
        autoload :StyleDict, "eikogram/pdf/model/type/structure_attributes"
        autoload :ClassMap, "eikogram/pdf/model/type/structure_attributes"
        autoload :StructureReference, "eikogram/pdf/model/type/structure_attributes"

        # Requirements handlers (s7.9.2, Catalog /Requirements).
        autoload :Requirements3DMarkup, "eikogram/pdf/model/type/requirements"
        autoload :RequirementsAcroFormInteract, "eikogram/pdf/model/type/requirements"
        autoload :RequirementsAction, "eikogram/pdf/model/type/requirements"
        autoload :RequirementsAttachment, "eikogram/pdf/model/type/requirements"
        autoload :RequirementsAttachmentEditing, "eikogram/pdf/model/type/requirements"
        autoload :RequirementsCollection, "eikogram/pdf/model/type/requirements"
        autoload :RequirementsCollectionEditing, "eikogram/pdf/model/type/requirements"
        autoload :RequirementsDPartInteract, "eikogram/pdf/model/type/requirements"
        autoload :RequirementsDigSig, "eikogram/pdf/model/type/requirements"
        autoload :RequirementsDigSigMDP, "eikogram/pdf/model/type/requirements"
        autoload :RequirementsDigSigValidation, "eikogram/pdf/model/type/requirements"
        autoload :RequirementsEnableJavaScripts, "eikogram/pdf/model/type/requirements"
        autoload :RequirementsEncryption, "eikogram/pdf/model/type/requirements"
        autoload :RequirementsGeospatial2D, "eikogram/pdf/model/type/requirements"
        autoload :RequirementsGeospatial3D, "eikogram/pdf/model/type/requirements"
        autoload :RequirementsHandler, "eikogram/pdf/model/type/requirements"
        autoload :RequirementsMarkup, "eikogram/pdf/model/type/requirements"
        autoload :RequirementsMultimedia, "eikogram/pdf/model/type/requirements"
        autoload :RequirementsNavigation, "eikogram/pdf/model/type/requirements"
        autoload :RequirementsOCAutoStates, "eikogram/pdf/model/type/requirements"
        autoload :RequirementsOCInteract, "eikogram/pdf/model/type/requirements"
        autoload :RequirementsPRC, "eikogram/pdf/model/type/requirements"
        autoload :RequirementsRichMedia, "eikogram/pdf/model/type/requirements"
        autoload :RequirementsSTEP, "eikogram/pdf/model/type/requirements"
        autoload :RequirementsSeparationSimulation, "eikogram/pdf/model/type/requirements"
        autoload :RequirementsTransitions, "eikogram/pdf/model/type/requirements"
        autoload :RequirementsU3D, "eikogram/pdf/model/type/requirements"
        autoload :RequirementsglTF, "eikogram/pdf/model/type/requirements"

        # Border style (s12.5.4). BorderEffect lives in its own file.
        autoload :BorderStyle, "eikogram/pdf/model/type/border_style"
        autoload :BorderEffect, "eikogram/pdf/model/type/border_effect"
      end
    end
  end
end
