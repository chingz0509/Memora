// All playback uses local sample screenshots. The page has no clipboard access.
const $ = selector => document.querySelector(selector);
const narrow = matchMedia('(max-width: 820px)');
const menu = $('.menu');
const nav = $('#nav');
function setMenu(open) {
  menu.hidden = !narrow.matches;
  nav.hidden = narrow.matches && !open;
  menu.setAttribute('aria-expanded', String(open));
}
menu.addEventListener('click', () => {
  setMenu(nav.hidden);
  if (!nav.hidden) nav.querySelector('a').focus({preventScroll:true});
});
document.addEventListener('click', event => {
  if (!menu.contains(event.target) && !nav.hidden && narrow.matches) {
    const anchor = event.target.closest('#nav a');
    if (anchor) {
      const target = $(anchor.hash);
      target.tabIndex = -1;
      target.focus({preventScroll:true});
    }
    setMenu(false);
  }
});
document.addEventListener('keydown', event => {
  if (event.key === 'Escape' && narrow.matches && !nav.hidden) {
    setMenu(false);
    menu.focus();
  }
});
narrow.addEventListener('change', () => setMenu(false));
setMenu(false);

const rail = $('.rail');
const paging = $('.paging');
const [back, forward] = paging.querySelectorAll('button');
function updateRail() {
  const end = rail.scrollWidth - rail.clientWidth;
  paging.hidden = end < 2;
  rail.tabIndex = paging.hidden ? -1 : 0;
  back.disabled = rail.scrollLeft < 1;
  forward.disabled = rail.scrollLeft >= end - 1;
}
function scrollClip(direction) {
  rail.scrollBy({
    left: direction * rail.scrollWidth / 5,
    behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'instant' : 'smooth'
  });
}
back.onclick = () => scrollClip(-1);
forward.onclick = () => scrollClip(1);
rail.addEventListener('scroll', updateRail);
new ResizeObserver(updateRail).observe(rail);
updateRail();

// Swap the hero preview for a user-controlled, inline walkthrough.
const demo = $('#demo');
const watch = $('#watch');
const shots = Array.from(demo.querySelectorAll('picture'));
const [play, prev, next, closeDemo] = demo.querySelectorAll('button');
const caption = demo.querySelector('.caption');
let frame = 0;
let timer;

function show(index) {
  frame = (index + shots.length) % shots.length;
  shots.forEach((shot, i) => { shot.hidden = i !== frame; });
  const label = shots[frame].querySelector('img').alt;
  caption.replaceChildren(...label.split(/([⇧⌥⌃⌘]+[A-Z])/).map((part, i) => {
    if (i % 2 === 0) return part;
    const key = document.createElement('kbd');
    key.textContent = part;
    return key;
  }));
}
function pause() {
  clearInterval(timer);
  timer = undefined;
  play.classList.remove('playing');
  play.setAttribute('aria-label', play.dataset.play);
}
function start() {
  pause();
  if (frame === shots.length - 1) show(0);
  play.classList.add('playing');
  play.setAttribute('aria-label', play.dataset.pause);
  timer = setInterval(() => {
    if (frame === shots.length - 1) pause();
    else show(frame + 1);
  }, 1600);
}
function dismissDemo() {
  pause();
  demo.hidden = true;
  watch.setAttribute('aria-expanded', 'false');
  rail.hidden = false;
  updateRail();
  watch.focus();
}
play.onclick = () => timer ? pause() : start();
prev.onclick = () => { pause(); show(frame - 1); };
next.onclick = () => { pause(); show(frame + 1); };
closeDemo.onclick = dismissDemo;
document.addEventListener('visibilitychange', () => { if (document.hidden) pause(); });
document.addEventListener('keydown', event => {
  if (event.key === 'Escape' && !demo.hidden && demo.contains(document.activeElement)) dismissDemo();
});
watch.onclick = event => {
  if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
  event.preventDefault();
  rail.hidden = true;
  paging.hidden = true;
  demo.hidden = false;
  watch.setAttribute('aria-expanded', 'true');
  show(0);
  play.focus({preventScroll:true});
  demo.scrollIntoView({block:'nearest'});
  start();
};

// On phones, open each screenshot at its native point size for closer reading.
const small = matchMedia('(max-width: 600px)');
document.querySelectorAll('.example').forEach(example => {
  const button = example.querySelector('.zoom');
  const pan = example.querySelector('.pan');
  function setZoom(expanded) {
    button.hidden = !small.matches;
    button.setAttribute('aria-label', expanded ? button.dataset.out : button.dataset.in);
    example.classList.toggle('expanded', expanded);
    pan.tabIndex = expanded ? 0 : -1;
    if (!expanded) pan.scrollLeft = 0;
  }
  button.onclick = () => {
    const top = button.getBoundingClientRect().top;
    setZoom(!example.classList.contains('expanded'));
    window.scrollBy({top: button.getBoundingClientRect().top - top, behavior:'instant'});
  };
  small.addEventListener('change', () => setZoom(false));
  setZoom(false);
});
