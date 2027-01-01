# Prints what the user typed in Claude Code sessions, oldest first.
#
# Usage: ruby user_messages.rb <Claude session ID | worktree path | .jsonl file>

require "json"

PROJECTS = File.expand_path("~/.claude/projects")
# Messages that Claude Code or agent-console adds under the user's name.
GENERATED = /\A(?:<task-notification|<command-|<local-command|\[SYSTEM NOTIFICATION|\[internal:message\]|Base directory for this skill:)/

def transcripts(target)
  return [ target ] if target.end_with?(".jsonl") && File.file?(target)
  # Claude Code names a project's directory after its path.
  return Dir[File.join(PROJECTS, File.realpath(target).gsub(/[^A-Za-z0-9]/, "-"), "*.jsonl")] if File.directory?(target)

  Dir[File.join(PROJECTS, "*", "#{target}*.jsonl")]
end

def user_content(entry)
  return if entry["isMeta"] || entry["isSidechain"]
  return entry.dig("message", "content") if entry["type"] == "user"

  # Messages sent while Claude was working are stored as attachments.
  attachment = entry["attachment"] || {}
  attachment["prompt"] if attachment["type"] == "queued_command" && attachment.dig("origin", "kind") == "human"
end

def typed_text(entry)
  content = user_content(entry)
  content = content.filter_map { |part| part["text"] if part["type"] == "text" }.join("\n") if content.is_a?(Array)
  text = content.to_s.gsub(%r{<system-reminder>.*?</system-reminder>}m, "").strip
  text unless text.empty? || text.match?(GENERATED)
end

abort "Usage: ruby #{$PROGRAM_NAME} <Claude session ID | worktree path | .jsonl file>" unless ARGV.one? && !ARGV.first.empty?

files = transcripts(ARGV.first)
abort "No session found for #{ARGV.first}" if files.empty?

messages = files.flat_map do |file|
  File.foreach(file).filter_map do |line|
    entry = JSON.parse(line)
    text = typed_text(entry)
    [ entry["timestamp"].to_s, File.basename(file, ".jsonl")[0, 8], text ] if text
  rescue JSON::ParserError
    nil # The last line can be incomplete while the session is running.
  end
end

messages.sort_by(&:first).each { |time, session, text| puts "[#{time[0, 16]} #{session}]", text, "" }
