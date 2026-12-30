/// Curated Truth or Dare prompt packs organized by intensity tier.
enum TruthOrDareTier { chill, deep, bold }

const Map<TruthOrDareTier, List<String>> truthPromptPacks = {
  TruthOrDareTier.chill: [
    'What is one goal you have been putting off this week, and why?',
    'Who in your circle inspires you the most right now?',
    'What song have you had on repeat lately?',
    'What habit has improved your daily routine the most this year?',
    'If you could master any skill overnight, what would it be?',
    'What is the best meal you have had this month?',
  ],
  TruthOrDareTier.deep: [
    'What is a belief you changed your mind about in the last year?',
    'What is something people often misunderstand about you?',
    'When was the last time you felt genuinely proud of yourself?',
    'What is one fear you want to outgrow before next year?',
    'Who is someone you wish you had thanked sooner?',
    'What kind of legacy do you want your friends to remember you for?',
  ],
  TruthOrDareTier.bold: [
    'What is the most spontaneous adventure you have ever said yes to?',
    'Who was the last person you stalked on social media?',
    'What is an unpopular opinion you will defend no matter what?',
    'What is the funniest excuse you ever used to skip an event?',
    'If you had to swap lives with someone in your group for a day, who?',
    'What is the boldest DM or message you have ever sent?',
  ],
};

const Map<TruthOrDareTier, List<String>> darePromptPacks = {
  TruthOrDareTier.chill: [
    'Send a voice note hyping up a friend you have not talked to this week.',
    'Share your current favorite song in a group chat.',
    'Step outside for 2 minutes of fresh air and take a photo of the sky.',
    'Drink a full glass of water right now and send a thumbs-up.',
    'Compliment the last person who texted you.',
    'Post a 7-second Story showing what is right in front of you.',
  ],
  TruthOrDareTier.deep: [
    'Send a 15-second voice note telling someone why you appreciate them.',
    'Write down 3 things you are grateful for today and share one.',
    'Invite a friend to an actual in-person meetup this week.',
    'Share a photo of a place that always calms you down.',
    'Ask someone in your chats a real question you have been holding back.',
    'Commit to one 10-minute focus sprint right after this round.',
  ],
  TruthOrDareTier.bold: [
    'Do 15 jumping jacks or a 30-second plank right now.',
    'Let the other player pick your status emoji for the next hour.',
    'Record a 10-second dramatic movie trailer voiceover about your day.',
    'Send your most recent non-private camera roll photo to the chat.',
    'Speak only in questions for the next 3 messages.',
    'Start a spontaneous Quest beacon or group poll right now.',
  ],
};
