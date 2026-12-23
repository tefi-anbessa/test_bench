# frozen_string_literal: true
# lib/generators/project_assistant/shared/generator_injection_helper.rb
#
# Regex-based injection primitives for retrofitting a non-standard action
# pair (e.g. import/create_import, copy/create_copies) onto an existing,
# already-generated controller/routes.rb. Shared by ImportGenerator and
# CopyGenerator - neither the route-section lookup, the resources-block
# rewriting, nor the before_action extension has anything import- or
# copy-specific about it; only the *content* each caller passes in
# (route action names, before_action method list) varies. Assumes the
# including generator defines its own `routes_path` (a Rails::Generators::
# NamedBase convention already followed by both).
module ProjectAssistant
  module Shared
    module GeneratorInjectionHelper
      def routes_section(content_or_context, context = nil)
        # Called either as routes_section(full_content, context) or
        # routes_section(context) (reads the file itself) - see call sites.
        content, ctx = context ? [content_or_context, context] : [File.read(routes_path), content_or_context]
        case ctx
        when "project"
          content[/^\s*resources :projects do\b.*?^\s*end # project nested routes\s*$/m]
        when "discipline"
          content[/^\s*resources :disciplines, shallow: true, only: \[\] do\b.*?^\s*end # discipline nested routes\s*$/m]
        end
      end

      # Rewrites the first recognized `resources :<plural>` shape found
      # within section_text to add block_lines (a complete sub-block, e.g.
      # ["collection do", "  get :import", "  post :import, action: :create_import", "end"])
      # - either nested inside an existing `resources :plural do ... end`
      # block, or as part of a freshly-built one if the existing shape is
      # just a bare/combined `resources` line with no block. Returns
      # [rewritten_text, true] on success, [section_text, false] if no
      # recognized shape was found.
      def rewrite_routes_section(section_text, plural, block_lines)
        plural_pattern = Regexp.escape(plural.to_s)

        # Shape: resources :plural[, opts] do ... end (already has a block)
        block_pattern = /^(?<indent>[ \t]*)resources :#{plural_pattern}\b(?<opts>[^\n]*?)\s+do[ \t]*\n/
        if (m = section_text.match(block_pattern))
          insertion = block_lines.map { |line| "#{m[:indent]}  #{line}\n" }.join
          rewritten = section_text.sub(block_pattern) { "#{m[:indent]}resources :#{plural}#{m[:opts]} do\n#{insertion}" }
          return [rewritten, true]
        end

        # Shape: bare/combined resources line, no block.
        line_pattern = /^(?<indent>[ \t]*)resources (?<before>(?::\w+,\s*)*):#{plural_pattern}(?<after>(?:,\s*:\w+)*)(?<only>,\s*only:\s*\[[^\]]*\])?[ \t]*\n/
        m = section_text.match(line_pattern)
        return [section_text, false] unless m

        others = "#{m[:before]}#{m[:after]}".split(",").map(&:strip).reject(&:empty?)
        lines = []
        lines << "#{m[:indent]}resources #{others.join(', ')}#{m[:only]}\n" if others.any?
        lines << "#{m[:indent]}resources :#{plural}#{m[:only]} do\n"
        block_lines.each { |line| lines << "#{m[:indent]}  #{line}\n" }
        lines << "#{m[:indent]}end\n"
        [section_text.sub(line_pattern) { lines.join }, true]
      end

      def pad_lines(text, prefix)
        text.lines.map { |l| l.strip.empty? ? l : "#{prefix}#{l}" }.join
      end

      # Extends an existing `before_action :method, only: [...]` (or
      # `%i[...]`) line's action list to also cover every name in
      # `actions` (e.g. %w[import create_import]), in place - never adds a
      # second before_action for the same method name (Rails' callback
      # system replaces an earlier registration entirely rather than
      # adding a second independent filter, confirmed directly - a method
      # registered under only: %i[a] then again under only: %i[b] never
      # ran for :a, only for :b). If the method has no :only clause at
      # all, it already runs for every action - left untouched. Returns
      # [new_content, true] if an existing registration was found
      # (extended or already-covered), or [content, false] if the method
      # isn't registered at all, so the caller knows to add a fresh line
      # for it.
      def extend_before_action(content, method, actions)
        # No \b after the escaped method name: for a bang method like
        # require_project!, the character before \b (!) and the one after
        # (usually a comma) are both non-word characters, so \b never
        # matches there at all - confirmed directly. The escaped name is
        # already unambiguous without it.
        pattern = /^([ \t]*)before_action :#{Regexp.escape(method)}(?=[,\s])([^\n]*)\n/
        m = content.match(pattern)
        return [content, false] unless m

        indent, rest = m[1], m[2]
        new_rest =
          if rest =~ /only:\s*%i\[([^\]]*)\]/
            items = ($1.split(/\s+/).reject(&:empty?) + actions).uniq
            rest.sub(/only:\s*%i\[[^\]]*\]/, "only: %i[#{items.join(' ')}]")
          elsif rest =~ /only:\s*\[([^\]]*)\]/
            items = ($1.split(",").map(&:strip).reject(&:empty?) + actions.map { |a| ":#{a}" }).uniq
            rest.sub(/only:\s*\[[^\]]*\]/, "only: [#{items.join(', ')}]")
          end

        return [content, true] if new_rest.nil? # no :only clause - already covers every action

        [content.sub(pattern) { "#{indent}before_action :#{method}#{new_rest}\n" }, true]
      end

      def abort_with(errors)
        return if errors.empty?
        say_status :error, "Validation failed:", :red
        errors.each { |e| say_status :error, "  - #{e}", :red }
        raise Thor::Error, "Aborting generator"
      end
    end
  end
end
