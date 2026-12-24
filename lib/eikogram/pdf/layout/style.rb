# frozen_string_literal: true

module Eikogram
  module Pdf
    module Layout
      # Immutable typographic + visual style. Updating a property
      # returns a new Style; the original is unchanged.
      #
      # Built-in presets (:base, :title, :heading1, :heading2, :heading3,
      # :code, :caption) can be loaded via +Style.new(:heading1)+ or
      # merged via +Style.new(base: :heading1, **overrides)+.
      class Style
        PROPERTIES = %i[
          font_name font_size font_options fill_color stroke_color
          fill_alpha stroke_alpha line_width line_spacing character_spacing
          word_spacing text_align vertical_align text_rendering_mode
          text_rise font_features text_decoration text_underline_color
          subscript superscript border padding margin border_color
          border_style border_radius background background_alpha
          overlap_overflow_alpha position text_transform word_break
          hyphenate language first_line_indent text_indent
        ].freeze

        # GLOBAL READ-ONLY: built once while the library loads, deep-frozen
        # and shareable, so every Ractor reads the same presets (an
        # unshareable constant raises Ractor::IsolationError in a worker
        # Ractor). A style merges a preset into its own hash; it never
        # mutates the preset.
        PRESETS = Ractor.make_shareable(
          {
            base: { font_name: "Helvetica", font_size: 10, line_spacing: 1.2,
                    fill_color: [0, 0, 0] },
            title: { font_name: "Helvetica-Bold", font_size: 24,
                     fill_color: [0, 0, 0] },
            heading1: { font_name: "Helvetica-Bold", font_size: 20,
                        fill_color: [0, 0, 0] },
            heading2: { font_name: "Helvetica-Bold", font_size: 16 },
            heading3: { font_name: "Helvetica-BoldOblique", font_size: 14 },
            code: { font_name: "Courier", font_size: 10 },
            caption: { font_name: "Helvetica-Oblique", font_size: 9,
                       fill_color: [0.3, 0.3, 0.3] },
          }
        )

        def initialize(name_or_base = nil, **opts)
          base = if name_or_base.is_a?(Hash)
                   name_or_base
                 elsif name_or_base.is_a?(Symbol)
                   PRESETS[name_or_base] || {}
                 else
                   {}
                 end
          @values = base.merge(opts).freeze
        end

        def update(**opts)
          self.class.new(@values.merge(opts))
        end
        alias dup_with update

        def to_h
          @values.dup
        end

        # The property readers are plain methods on purpose. A method defined
        # by `define_method` carries the defining block as an unshareable
        # Proc, and Ruby refuses to call it from a worker Ractor ("defined
        # with an un-shareable Proc in a different Ractor").
        def font_name; @values[:font_name]; end
        def font_size; @values[:font_size]; end
        def font_options; @values[:font_options]; end
        def fill_color; @values[:fill_color]; end
        def stroke_color; @values[:stroke_color]; end
        def fill_alpha; @values[:fill_alpha]; end
        def stroke_alpha; @values[:stroke_alpha]; end
        def line_width; @values[:line_width]; end
        def line_spacing; @values[:line_spacing]; end
        def character_spacing; @values[:character_spacing]; end
        def word_spacing; @values[:word_spacing]; end
        def text_align; @values[:text_align]; end
        def vertical_align; @values[:vertical_align]; end
        def text_rendering_mode; @values[:text_rendering_mode]; end
        def text_rise; @values[:text_rise]; end
        def font_features; @values[:font_features]; end
        def text_decoration; @values[:text_decoration]; end
        def text_underline_color; @values[:text_underline_color]; end
        def subscript; @values[:subscript]; end
        def superscript; @values[:superscript]; end
        def border; @values[:border]; end
        def padding; @values[:padding]; end
        def margin; @values[:margin]; end
        def border_color; @values[:border_color]; end
        def border_style; @values[:border_style]; end
        def border_radius; @values[:border_radius]; end
        def background; @values[:background]; end
        def background_alpha; @values[:background_alpha]; end
        def overlap_overflow_alpha; @values[:overlap_overflow_alpha]; end
        def position; @values[:position]; end
        def text_transform; @values[:text_transform]; end
        def word_break; @values[:word_break]; end
        def hyphenate; @values[:hyphenate]; end
        def language; @values[:language]; end
        def first_line_indent; @values[:first_line_indent]; end
        def text_indent; @values[:text_indent]; end
      end
    end
  end
end
