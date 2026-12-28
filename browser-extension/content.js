(function () {
  const hideNSFW = () => {
    const host = location.hostname;

    if (host.includes('reddit.com')) {
      document.querySelectorAll('shreddit-post[nsfw], [data-testid="nsfw-badge"], .nsfw-stamp').forEach(el => {
        const card = el.closest('shreddit-post, article, .thing') || el;
        card.style.display = 'none';
      });
    }

    if (host.includes('x.com') || host.includes('twitter.com')) {
      document.querySelectorAll('[data-testid="tweet"] span, [data-testid="cellInnerDiv"] span').forEach(span => {
        const txt = (span.textContent || '').toLowerCase();
        if (txt.includes('potentially sensitive content') || txt.includes('sensitive media') || txt.includes('age-restricted')) {
          const tweet = span.closest('[data-testid="tweet"], [data-testid="cellInnerDiv"]');
          if (tweet) tweet.style.display = 'none';
        }
      });
    }

    if (host.includes('instagram.com')) {
      document.querySelectorAll('article span, main span').forEach(span => {
        const txt = (span.textContent || '').toLowerCase();
        if (txt.includes('sensitive content') && txt.length < 80) {
          const post = span.closest('article') || span.parentElement?.parentElement;
          if (post) {
            post.style.filter = 'blur(24px)';
            post.style.pointerEvents = 'none';
          }
        }
      });
    }
  };

  hideNSFW();
  new MutationObserver(hideNSFW).observe(document.documentElement, { childList: true, subtree: true });
})();
