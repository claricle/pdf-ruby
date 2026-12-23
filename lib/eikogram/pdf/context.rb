# frozen_string_literal: true

require "logger"

module Eikogram
  module Pdf
    # CONTEXT: the per-Ractor state of the PDF runtime.
    #
    # Owner rule (CONTEXT-ARCHITECTURE.md): every piece of class-level state
    # is exactly one of
    #
    #   GLOBAL READ-ONLY — built once, deep-frozen and `Ractor.make_shareable`,
    #   so every Ractor reads the same object (e.g. `Font::GlyphList::TABLE`,
    #   or the published registry snapshots below); or
    #   CONTEXT — per Ractor, never shared unless explicitly useful and safe.
    #
    # Everything of the second kind lives in this class behind ONE
    # Ractor-local slot (`Eikogram::Pdf.context`). The gem therefore has no
    # class-level ivars to mutate at runtime: reading an unshareable class
    # ivar raises Ractor::IsolationError in a worker Ractor, and writing one
    # from a worker always raises.
    #
    # Registries are the one place where both halves apply. The table a Ractor
    # mutates is CONTEXT; the table the main Ractor built while the library
    # loaded is published as GLOBAL READ-ONLY content, so a worker Ractor
    # starts from a shallow copy of it instead of an empty table (the class
    # bodies that self-register run only once, in whichever Ractor loads them).
    class Context
      # The Ractor-local slot the context is stored under.
      STORE_KEY = :eikogram_pdf_context

      # `Ractor.current[]` is Ractor-local storage on Ruby 3.4+;
      # `Thread.current[]` is the pre-3.4 fallback.
      RACTOR_LOCAL_STORE = begin
        Ractor.instance_method(:[])
        true
      rescue NameError
        false
      end
      private_constant :RACTOR_LOCAL_STORE

      class << self
        # The Ractor-local storage of the current Ractor.
        def store
          RACTOR_LOCAL_STORE ? Ractor.current : Thread.current
        end

        # The published GLOBAL READ-ONLY registry snapshots
        # ({ Symbol => table }), or nil before the first publication.
        # Shareable, so a worker Ractor can read what the main Ractor built.
        def published_registry(name)
          table = published_registries
          table&.[](name)
        end

        # Publish +table+ as the GLOBAL READ-ONLY snapshot of the +name+
        # registry. Only the main Ractor can publish: overwriting a class
        # ivar from a worker raises Ractor::IsolationError, and a registry
        # entry that cannot be isolated raises too — both mean "this table
        # stays CONTEXT-only", which is safe but not shared.
        #
        # Values must be global read-only content (Classes, Modules, procs
        # defined in a module body): the snapshot is a deep-frozen shallow
        # copy, so nested mutable values would be frozen in place.
        def publish_registry(name, table)
          snapshot = Ractor.make_shareable(table.dup)
          @published_registries = Ractor.make_shareable(
            (published_registries || {}).merge(name => snapshot)
          )
        rescue Ractor::IsolationError, ArgumentError
          nil
        end

        private

        def published_registries
          @published_registries
        end
      end

      def initialize(logger: nil)
        @logger = logger
        @text_shaper = nil
        @registries = {}
        @ordered_registries = {}
        @memos = {}
        @loaded = {}
        @own_fields = {}
        @arlington_definitions = {}
        @arlington_loaded_names = {}
      end

      # ---- Configuration -------------------------------------------------

      # The gem logger. Built lazily from $stderr (WARN).
      def logger
        @logger ||= Logger.new($stderr, level: Logger::WARN)
      end

      # @!attribute [w] logger
      attr_writer :logger

      # The registered text shaper implementation
      # (Eikogram::Pdf::Layout::TextShaper.implementation).
      attr_accessor :text_shaper

      # ---- Registries: open/closed extension points ----------------------

      # The +name+ registry: a mutable table for THIS Ractor, seeded from the
      # published global read-only snapshot when the Ractor first asks.
      def registry(name)
        @registries[name] ||= seed(name, {})
      end

      # Register +value+ under +key+ in the +name+ registry.
      def register(name, key, value)
        registry(name)[key] = value
        self.class.publish_registry(name, registry(name))
        value
      end

      # Empty the +name+ registry.
      def clear_registry(name)
        registry(name).clear
        self.class.publish_registry(name, registry(name))
        self
      end

      # An ordered registry: entries are tried in order, first match wins.
      def ordered_registry(name)
        @ordered_registries[name] ||= seed(name, [])
      end

      # Try +value+ before the entries already registered.
      def register_first(name, value)
        ordered_registry(name).unshift(value)
        self.class.publish_registry(name, ordered_registry(name))
        value
      end

      # Try +value+ after the entries already registered.
      def register_last(name, value)
        ordered_registry(name) << value
        self.class.publish_registry(name, ordered_registry(name))
        value
      end

      # Empty the ordered +name+ registry.
      def clear_ordered_registry(name)
        ordered_registry(name).clear
        self.class.publish_registry(name, ordered_registry(name))
        self
      end

      # ---- Memo caches: derived global read-only content -----------------

      # The +name+ memo cache. Memoized values are per Ractor: a cache that
      # keeps growing cannot be shareable, so each Ractor derives its own
      # copy of content that is itself read-only.
      def memo(name)
        @memos[name] ||= {}
      end

      # ---- One-shot ("eager loaded") flags -------------------------------

      def mark_loaded(name)
        @loaded[name] = true
      end

      def loaded?(name)
        @loaded.fetch(name, false)
      end

      # ---- Per-class declarative metadata --------------------------------
      #
      # Field sets and Arlington definitions are derived from the vendored
      # TSVs. The *declaration* is global read-only (a frozen TSV name on the
      # class); the materialized metadata is CONTEXT, because it holds
      # mutable value objects and a class body runs only once per process.
      # Each Ractor materializes its own copy on first use.

      # { pdf_name => Fields::Field } declared on +klass+.
      def own_fields(klass)
        @own_fields[klass] ||= {}
      end

      # The parsed Arlington definition of +klass+, if materialized here.
      def arlington_definition(klass)
        @arlington_definitions[klass]
      end

      def set_arlington_definition(klass, definition)
        @arlington_definitions[klass] = definition
      end

      # The TSV name +klass+ has materialized in THIS Ractor, or nil.
      def arlington_loaded_name(klass)
        @arlington_loaded_names[klass]
      end

      def set_arlington_loaded_name(klass, name)
        @arlington_loaded_names[klass] = name
      end

      private

      # A fresh per-Ractor table: a shallow copy of the published global
      # read-only snapshot when there is one, empty otherwise.
      def seed(name, empty)
        published = self.class.published_registry(name)
        published ? published.dup : empty
      end
    end
  end
end
