# frozen_string_literal: true

describe DiscourseDiscordChatBridge::Bridge do
  it "splits long messages without splitting surrogate pairs" do
    text = "a" * 1999 + "😀" + "b"
    expect(described_class.chunks(text)).to eq(["a" * 1999, "😀b"])
  end

  it "accepts only well-formed gateway events" do
    expect(described_class.valid_event?({ "type" => "delete", "channel_id" => "1", "message_id" => "2" })).to eq(true)
    expect(described_class.valid_event?({ "type" => "delete", "channel_id" => 1, "message_id" => "2" })).to eq(false)
    expect(described_class.valid_event?([])).to eq(false)
  end

  it "neutralizes mentions and ignores non-Discord attachment URLs" do
    raw = described_class.raw({ "author" => "**Alice**", "content" => "@everyone hi",
      "attachments" => ["https://example.org/file", "https://cdn.discordapp.com/file"] })
    expect(raw).to include("**Alice (Discord):**", "@\u200Beveryone", "https://cdn.discordapp.com/file")
    expect(raw).not_to include("https://example.org")
  end
end
