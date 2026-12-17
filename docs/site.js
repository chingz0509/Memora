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

const shots = Array.from(document.querySelectorAll('.screen img'));
const scenes = Array.from(document.querySelectorAll('.scene button'));
const [play, prev, next] = document.querySelectorAll('figcaption button');
const caption = $('figcaption span');
const demo = $('#demo');
let frame = 0;
let timer;
function show(index) {
  frame = (index + shots.length) % shots.length;
  shots.forEach((shot, i) => { shot.hidden = i !== frame; });
  caption.textContent = shots[frame].alt;
  const active = frame < 2 ? 0 : frame < 4 ? 1 : 2;
  scenes.forEach((button, i) => button.setAttribute('aria-pressed', String(i === active)));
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
for (const button of [play, prev, next]) button.hidden = false;
play.onclick = () => timer ? pause() : start();
prev.onclick = () => { pause(); show(frame - 1); };
next.onclick = () => { pause(); show(frame + 1); };
document.addEventListener('visibilitychange', () => { if (document.hidden) pause(); });
function reveal() {
  const rect = demo.getBoundingClientRect();
  if (rect.top < 0 || rect.bottom > innerHeight) demo.scrollIntoView({block:'center'});
}
scenes.forEach(button => {
  button.disabled = false;
  button.onclick = () => {
    pause();
    show(Number(button.dataset.step));
    reveal();
  };
});
$('#watch').onclick = event => {
  event.preventDefault();
  reveal();
  play.focus({preventScroll:true});
  show(0);
  start();
};
show(0);
