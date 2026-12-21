# frozen_string_literal: true

module Eikogram
  module Pdf
    module Content
      class Canvas
        attr_reader :stream, :document, :serializer, :used_fonts, :used_xobjects

        def initialize(stream, document: nil)
          Eikogram::Pdf::Content::Operator.eager_load!
          @stream = stream
          @document = document || stream.document
          @serializer = Eikogram::Pdf::Serializer.new
          @used_fonts = {}
          @used_xobjects = {}
          ensure_stream_payload
        end

        def save_graphics_state(&)
          emit_op Eikogram::Pdf::Content::Operator::SaveGraphicsState
          if block_given?
            begin
              yield self
            ensure
              emit_op Eikogram::Pdf::Content::Operator::RestoreGraphicsState
            end
          end
          self
        end
        alias with_graphics_state save_graphics_state

        def translate(tx, ty, &)
          concat(1, 0, 0, 1, tx, ty, &)
        end

        def scale(sx, sy = sx, &)
          concat(sx, 0, 0, sy, 0, 0, &)
        end

        def rotate(angle_in_radians, &)
          c = Math.cos(angle_in_radians)
          s = Math.sin(angle_in_radians)
          concat(c, s, -s, c, 0, 0, &)
        end

        def concat(a, b, c, d, e, f, &)
          return emit_op(Eikogram::Pdf::Content::Operator::ConcatMatrix, a, b, c, d, e, f) unless block_given?

          save_graphics_state do
            emit_op(Eikogram::Pdf::Content::Operator::ConcatMatrix, a, b, c, d, e, f)
            yield self
          end
          self
        end

        def move_to(x, y)
          emit_op(Eikogram::Pdf::Content::Operator::MoveTo, x, y)
          self
        end

        def line_to(x, y)
          emit_op(Eikogram::Pdf::Content::Operator::LineTo, x, y)
          self
        end

        def line(x1 = nil, y1 = nil, x2 = nil, y2 = nil, from: nil, to: nil)
          if from && to
            x1, y1 = from
            x2, y2 = to
          end
          move_to(x1, y1).line_to(x2, y2)
        end

        # Draw a connected polyline through +points+. Each point is
        # [x, y]. If +close+ is true, append a close-path operator.
        def polyline(points, close: false)
          return self if points.empty?

          first = points.first
          move_to(first[0], first[1])
          points.drop(1).each { |x, y| line_to(x, y) }
          close_path if close
          self
        end

        # Draw a closed polygon through +points+.
        def polygon(points)
          polyline(points, close: true)
        end

        # Approximate a circular arc from +start_angle+ to +end_angle+
        # (radians) centered at (cx, cy) with +radius+. Uses 16-line
        # segment approximation per full revolution.
        def arc(cx, cy, radius, start_angle:, end_angle:, segments_per_rev: 16)
          span = end_angle - start_angle
          return self if span.abs < 1e-6

          seg_count = [(segments_per_rev * span.abs / (2 * Math::PI)).ceil, 1].max
          step = span / seg_count
          seg_count.times do |i|
            a0 = start_angle + (i * step)
            a1 = a0 + step
            x0 = cx + (radius * Math.cos(a0))
            y0 = cy + (radius * Math.sin(a0))
            x1 = cx + (radius * Math.cos(a1))
            y1 = cy + (radius * Math.sin(a1))
            i.zero? ? move_to(x0, y0) : line_to(x0, y0)
            line_to(x1, y1)
          end
          self
        end

        # Full circle centered at (cx, cy) with +radius+.
        def circle(cx, cy, radius)
          arc(cx, cy, radius, start_angle: 0, end_angle: 2 * Math::PI)
          close_path
        end

        # Ellipse centered at (cx, cy) with x/y radii (rx, ry).
        # Built from a scaled circle.
        def ellipse(cx, cy, rx, ry)
          save_graphics_state do
            translate(cx, cy)
            concat(1, 0, 0, 1, 0, 0)
            # Approximate ellipse by scaling a unit circle.
            segments = 32
            segments.times do |i|
              a0 = (i / segments.to_f) * 2 * Math::PI
              a1 = ((i + 1) / segments.to_f) * 2 * Math::PI
              x0 = rx * Math.cos(a0)
              y0 = ry * Math.sin(a0)
              x1 = rx * Math.cos(a1)
              y1 = ry * Math.sin(a1)
              i.zero? ? move_to(x0, y0) : line_to(x0, y0)
              line_to(x1, y1)
            end
            close_path
          end
          self
        end

        # Rectangle with rounded corners. +radius+ is the corner radius
        # (a single value or 4-element [tl, tr, br, bl]).
        def rounded_rectangle(x, y, width, height, radius)
          radii = radius.is_a?(::Array) ? radius : [radius] * 4
          tl, tr, br, bl = radii
          # bottom edge
          move_to(x + bl, y)
          line_to(x + width - br, y)
          corner(x + width - br, y, x + width, y + br)
          line_to(x + width, y + height - tr)
          corner(x + width, y + height - tr,
                 x + width - tr, y + height)
          line_to(x + tl, y + height)
          corner(x + tl, y + height, x, y + height - tl)
          line_to(x, y + bl)
          corner(x, y + bl, x + bl, y)
          close_path
          self
        end

        # Convenience alias matching HexaPDF's naming. Accepts either
        # an Array (interpreted as the dash array, phase 0) or an
        # [array, phase] pair.
        def dash=(spec)
          array, phase = case spec
                         when ::Array
                           if spec.first.is_a?(::Array)
                             spec
                           else
                             [spec, 0]
                           end
                         else
                           [[spec], 0]
                         end
          emit_op(Eikogram::Pdf::Content::Operator::DashPattern, array, phase)
        end

        # Draw a quarter-circle corner from (x0, y0) to (x1, y1) by
        # multi-segment linear interpolation. Adequate for typical
        # radii (< 30 pts); for larger radii use curve_to directly.
        def corner(x0, y0, x1, y1)
          segments = 6
          segments.times do |i|
            t = (i + 1) / segments.to_f
            line_to(x0 + ((x1 - x0) * t), y0 + ((y1 - y0) * t))
          end
        end

        def curve_to(c1x, c1y, c2x, c2y, x, y)
          emit_op(Eikogram::Pdf::Content::Operator::CurveTo, c1x, c1y, c2x, c2y, x, y)
          self
        end

        def rectangle(x = nil, y = nil, w = nil, h = nil,
                      point: nil, width: nil, height: nil)
          x, y = point if point
          w = width if w.nil?
          h = height if h.nil?
          raise ArgumentError, "rectangle needs x, y, width and height" if [x, y, w, h].any?(&:nil?)

          emit_op(Eikogram::Pdf::Content::Operator::Rectangle, x, y, w, h)
          self
        end

        def close_path
          emit_op(Eikogram::Pdf::Content::Operator::ClosePath)
          self
        end

        def stroke
          emit_op(Eikogram::Pdf::Content::Operator::Stroke)
          self
        end

        def fill(rule: :nonzero)
          op = rule == :even_odd ?
                 Eikogram::Pdf::Content::Operator::FillEvenOdd :
                 Eikogram::Pdf::Content::Operator::FillNonZero
          emit_op(op)
          self
        end

        def fill_stroke(rule: :nonzero)
          op = rule == :even_odd ?
                 Eikogram::Pdf::Content::Operator::FillStrokeEvenOdd :
                 Eikogram::Pdf::Content::Operator::FillStrokeNonZero
          emit_op(op)
          self
        end

        def end_path
          emit_op(Eikogram::Pdf::Content::Operator::EndPath)
          self
        end

        def clip
          emit_op(Eikogram::Pdf::Content::Operator::ClipNonZero)
          emit_op(Eikogram::Pdf::Content::Operator::EndPath)
          self
        end

        def clip_even_odd
          emit_op(Eikogram::Pdf::Content::Operator::ClipEvenOdd)
          emit_op(Eikogram::Pdf::Content::Operator::EndPath)
          self
        end

        def fill_shading(name)
          append(" /#{name} sh\n")
          self
        end

        def fill_color(color)
          case color
          in [Symbol | String => family, *rest]
            emit_color_op(true, family.to_sym, rest)
          else
            emit_color_op(true, :gray, [color])
          end
          self
        end

        def stroke_color(color)
          case color
          in [Symbol | String => family, *rest]
            emit_color_op(false, family.to_sym, rest)
          else
            emit_color_op(false, :gray, [color])
          end
          self
        end

        def opacity=(alpha)
          emit_op(Eikogram::Pdf::Content::Operator::ApplyExtGState,
                  create_ext_g_state(ca: alpha, CA: alpha))
        end

        def blend_mode=(mode)
          emit_op(Eikogram::Pdf::Content::Operator::ApplyExtGState,
                  create_ext_g_state(BM: mode.to_s))
        end

        def with_transparency(opacity: 1.0, blend_mode: nil, &)
          save_graphics_state do
            self.opacity = opacity if opacity < 1.0
            self.blend_mode = blend_mode if blend_mode
            yield self
          end
          self
        end

        def draw_image(name, at: nil, width: nil, height: nil, matrix: nil)
          if matrix
            a, b, c, d, e, f = matrix
            invoke_xobject(name, matrix: [a, b, c, d, e, f])
          else
            invoke_xobject(name, matrix: [width, 0, 0, height, 0, 0],
                                 pre_translate: at)
          end
          self
        end

        def draw_image_matrix(name, a:, b:, c:, d:, e:, f:)
          invoke_xobject(name, matrix: [a, b, c, d, e, f])
          self
        end

        # Draw a Form XObject by resource name at (x, y) with an optional
        # matrix transform. Public API for page stamping, form flattening,
        # and appearance-stream embedding.
        # @param name [Symbol] the resource name in /Resources /XObject.
        # @param at [Array<Numeric>] x, y translation.
        # @param matrix [Array<Numeric>, nil] 6-element transform matrix.
        def draw_form_xobject(name, at: [0, 0], matrix: nil)
          translate = matrix.nil? ? at : nil
          invoke_xobject(name, matrix: matrix, pre_translate: translate)
          self
        end

        # Invoke an XObject (/Do) inside a saved graphics state, applying
        # an optional translation then a 6-element transform matrix.
        def invoke_xobject(name, matrix: nil, pre_translate: nil)
          @used_xobjects[name] = true
          save_graphics_state do
            translate(pre_translate[0], pre_translate[1]) if pre_translate
            if matrix
              a, b, c, d, e, f = matrix
              emit_op(Eikogram::Pdf::Content::Operator::ConcatMatrix, a, b, c, d, e, f)
            end
            emit_op(Eikogram::Pdf::Content::Operator::InvokeXObject, name)
          end
          self
        end

        # Emit an inline image (BI ... ID ... EI) directly into the
        # content stream. Avoids the /Resources /XObject registration
        # overhead for one-shot images. The +dict+ keys are the image
        # header keys (/W, /H, /CS, /BPC, /F, etc.); +data+ is the
        # encoded image bytes (raw, Flate-compressed, or DCT).
        #
        # @param dict [Hash{Symbol=>Object}] inline image header entries
        #   (e.g. { W: 100, H: 100, CS: :RGB, BPC: 8, F: :DCTDecode }).
        # @param data [String] raw image bytes (binary-encoded).
        def inline_image(dict:, data:)
          header = +"BI\n"
          dict.each do |k, v|
            header << @serializer.serialize(k) << " " << @serializer.serialize(v) << "\n"
          end
          header << "ID\n"
          append(header)
          append(data)
          append("\nEI\n")
          self
        end

        def text(str, at:, font:, size:, char_spacing: nil, word_spacing: nil)
          @used_fonts[font] = size
          @document&.fonts&.register_usage(font, str)
          encoded = encode_for_font(str.to_s, font)
          emit_op(Eikogram::Pdf::Content::Operator::BeginText)
          emit_op(Eikogram::Pdf::Content::Operator::SetTextMatrix, 1, 0, 0, 1, at[0], at[1])
          emit_op(Eikogram::Pdf::Content::Operator::Font, font, size)
          emit_op(Eikogram::Pdf::Content::Operator::CharSpacing, char_spacing) if char_spacing
          emit_op(Eikogram::Pdf::Content::Operator::WordSpacing, word_spacing) if word_spacing
          emit_op(Eikogram::Pdf::Content::Operator::ShowText, encoded)
          emit_op(Eikogram::Pdf::Content::Operator::EndText)
          self
        end

        def text_lines(lines, font:, size:, at:, leading: nil, char_spacing: nil,
                       word_spacing: nil)
          lead = leading || (size * 1.2)
          x, y = at
          lines.each do |line|
            text(line, at: [x, y], font: font, size: size,
                       char_spacing: char_spacing, word_spacing: word_spacing)
            y -= lead
          end
          self
        end

        def text_rich(runs, at:)
          emit_op(Eikogram::Pdf::Content::Operator::BeginText)
          cx, cy = at
          runs.each do |run|
            @used_fonts[run[:font]] = run[:size]
            emit_op(Eikogram::Pdf::Content::Operator::SetTextMatrix, 1, 0, 0, 1, cx, cy)
            emit_op(Eikogram::Pdf::Content::Operator::Font, run[:font], run[:size])
            fill_color(run[:color]) if run[:color]
            emit_op(Eikogram::Pdf::Content::Operator::ShowText,
                    encode_for_font(run[:text].to_s, run[:font]))
            advance = @document&.fonts&.measure_text(
              run[:text], font: run[:font], size: run[:size]
            ) || 0
            cx += advance
          end
          emit_op(Eikogram::Pdf::Content::Operator::EndText)
          self
        end

        def line_width=(n)
          emit_op(Eikogram::Pdf::Content::Operator::LineWidth, n)
        end

        def line_cap=(n)
          emit_op(Eikogram::Pdf::Content::Operator::LineCap, n)
        end

        def line_join=(n)
          emit_op(Eikogram::Pdf::Content::Operator::LineJoin, n)
        end

        def miter_limit=(n)
          emit_op(Eikogram::Pdf::Content::Operator::MiterLimit, n)
        end

        def dash_pattern=(spec)
          array, phase = spec.is_a?(::Array) ? spec : [spec, 0]
          emit_op(Eikogram::Pdf::Content::Operator::DashPattern, array, phase)
        end

        def marked_content(tag, properties = nil, &)
          if properties
            emit_op(Eikogram::Pdf::Content::Operator::BeginMarkedContentWithProperties,
                    tag, properties)
          else
            emit_op(Eikogram::Pdf::Content::Operator::BeginMarkedContent, tag)
          end
          return self unless block_given?

          begin
            yield self
          ensure
            emit_op(Eikogram::Pdf::Content::Operator::EndMarkedContent)
          end
          self
        end

        def end_marked_content
          emit_op(Eikogram::Pdf::Content::Operator::EndMarkedContent)
          self
        end

        def tagged(tag, mcid: nil, **props, &)
          p = props.dup
          p[:MCID] = mcid if mcid
          p = nil if p.empty?
          marked_content(tag, p, &)
        end

        def artifact(type = nil, &)
          if type
            marked_content(:Artifact, { Type: type }, &)
          else
            marked_content(:Artifact, &)
          end
        end

        def populate_resources!(page)
          r = page.value[:Resources]
          r = {} unless r.is_a?(::Hash)
          unless @used_fonts.empty?
            fd = r[:Font] || {}
            @used_fonts.each_key { |n| fd[n] = fd[n] || n }
            r[:Font] = fd
          end
          unless @used_xobjects.empty?
            xd = r[:XObject] || {}
            @used_xobjects.each_key { |n| xd[n] = xd[n] || n }
            r[:XObject] = xd
          end
          page.value[:Resources] = r
        end

        def emit_op(op_class, *operands)
          bytes = op_class.serialize(@serializer, *operands)
          append(bytes)
        end

        private

        def ensure_stream_payload
          @stream.stream = "" unless @stream.stream.is_a?(::String)
        end

        def append(bytes)
          @stream.stream = (@stream.stream || +"") + bytes.to_s
        end

        def emit_color_op(fill, family, rest)
          emit_op(color_op_class(family, fill), *rest)
        end

        def color_op_class(family, fill)
          case [family, fill]
          in [:gray, true] then Eikogram::Pdf::Content::Operator::FillGray
          in [:gray, false] then Eikogram::Pdf::Content::Operator::StrokeGray
          in [:rgb, true] then Eikogram::Pdf::Content::Operator::FillRGB
          in [:rgb, false] then Eikogram::Pdf::Content::Operator::StrokeRGB
          in [:cmyk, true] then Eikogram::Pdf::Content::Operator::FillCMYK
          in [:cmyk, false] then Eikogram::Pdf::Content::Operator::StrokeCMYK
          else
            raise ArgumentError, "unknown color family #{family.inspect}"
          end
        end

        def encode_for_font(text, font_resource)
          return text.b if text.encoding == Encoding::BINARY

          fonts = @document&.fonts
          return text.b unless fonts&.encoding_for(font_resource)

          fonts.encode_text(text, font_resource)
        end

        def create_ext_g_state(**fields)
          @ext_g_state_counter ||= 0
          @ext_g_state_counter += 1
          name = :"GS#{@ext_g_state_counter}"
          gs = @document.add(
            { Type: :ExtGState }.merge!(fields),
            type: Eikogram::Pdf::Model::Cos::Dictionary
          )
          r = @stream.value[:Resources] || {}
          eg = r[:ExtGState] || {}
          eg[name] = gs.ref
          r[:ExtGState] = eg
          @stream.value[:Resources] = r
          name
        end
      end
    end
  end
end
