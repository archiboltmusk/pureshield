(function () {
  const hideNSFW = () => {
    const host = location.hostname;
    if (host.includes('reddit.com')) {
      document.querySelectorAll('shreddit-post[nsfw], [data-testid="nsfw-badge"]').forEach(el => {
        const card = el.closest('shreddit-post, article') || el;
        card.style.display = 'none';
      });
    }
    if (host.includes('x.com')) {
      document.querySelectorAll('[data-testid="tweet"] span').forEach(span => {
        const txt = (span.textContent || '').toLowerCase();
        if (txt.includes('potentially sensitive content') || txt.includes('sensitive media')) {
          const tweet = span.closest('[data-testid="tweet"]');
          if (tweet) tweet.style.display = 'none';
        }
      });
    }
  };
  hideNSFW();
  new MutationObserver(hideNSFW).observe(document.documentElement, { childList: true, subtree: true });
})();
