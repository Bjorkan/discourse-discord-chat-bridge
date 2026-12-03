# frozen_string_literal: true

describe DiscourseDiscordChatBridge::Mapping do
  it "preserves large Discord IDs as strings" do
    entries = described_class.parse("42:123456789012345678|43:987654321098765432")
    expect(entries.map(&:discourse_id)).to eq([42, 43])
    expect(entries.first.discord_id).to eq("123456789012345678")
  end

  it "rejects duplicate destinations and malformed entries" do
    expect { described_class.parse("42:123|43:123") }.to raise_error(ArgumentError)
    expect { described_class.parse("42:123|42:456") }.to raise_error(ArgumentError)
    expect { described_class.parse("42:-123") }.to raise_error(ArgumentError)
    expect { described_class.parse("42:123:9") }.to raise_error(ArgumentError)
  end
end
