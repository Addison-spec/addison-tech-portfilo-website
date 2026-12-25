// phone menu
const menu = document.querySelector('#menu');
const menuButton = document.querySelector('.menu-button');

function setMenu(open) {
  menu.classList.toggle('is-open', open);
  menuButton.setAttribute('aria-expanded', open);
  menuButton.textContent = open ? 'Close' : 'Menu';
}

menuButton.addEventListener('click', () => setMenu(!menu.classList.contains('is-open')));
menu.addEventListener('click', (event) => { if (event.target.matches('a')) setMenu(false); });
document.addEventListener('keydown', (event) => { if (event.key === 'Escape') setMenu(false); });

// sample till
const price = 68500;
const lowLevel = 5;
let stock = 7;
let total = 0;
let receipt = 40;

const totalText = document.querySelector('#till-total');
const stockText = document.querySelector('#till-stock');
const sellButton = document.querySelector('#till-sell');
const log = document.querySelector('#till-log');
const naira = (amount) => '₦' + amount.toLocaleString('en-NG');

function addToLog(text, warning = false) {
  const line = document.createElement('li');
  line.textContent = text;
  if (warning) line.className = 'is-warning';
  log.prepend(line);
  while (log.children.length > 5) log.lastElementChild.remove();
}

function drawTill() {
  totalText.textContent = naira(total);
  stockText.textContent = stock;
  stockText.classList.toggle('is-low', stock <= lowLevel);
  sellButton.textContent = stock === 0 ? 'Receive 7 new bags' : 'Sell one bag';
}

sellButton.addEventListener('click', () => {
  if (stock === 0) {
    stock = 7;
    addToLog('7 bags received into stock.');
    drawTill();
    return;
  }

  if (total === 0) log.replaceChildren();
  stock -= 1;
  total += price;
  receipt += 1;
  addToLog(`Receipt ${receipt}: ${naira(price)} paid, ${stock} left in stock.`);
  if (stock === lowLevel) addToLog('Owner emailed: rice is running low.', true);
  if (stock === 0) addToLog('Owner emailed: rice has finished.', true);
  drawTill();
});

// contact form
const form = document.querySelector('#contact-form');
const status = document.querySelector('#form-status');

// to use email instead, remove data-whatsapp from the form in index.html
function openWhatsApp(number) {
  const data = new FormData(form);
  const text = `Hello Addison Tech, my name is ${data.get('name')}.\n\n${data.get('message')}\n\nReach me on: ${data.get('reach')}`;
  const link = `https://wa.me/${number}?text=${encodeURIComponent(text)}`;
  const tab = window.open(link, '_blank');
  if (tab) tab.opener = null;
  else window.location.href = link;
  status.classList.remove('is-error');
  status.textContent = 'WhatsApp is opening. Press send there to finish.';
}

form.addEventListener('submit', async (event) => {
  event.preventDefault();
  if (form.dataset.whatsapp) {
    openWhatsApp(form.dataset.whatsapp);
    return;
  }

  const button = form.querySelector('button');
  button.disabled = true;
  status.classList.remove('is-error');
  status.textContent = 'Sending...';

  try {
    const response = await fetch(form.action, {
      method: 'POST',
      body: new FormData(form),
      headers: { Accept: 'application/json' },
    });
    const result = await response.json();
    status.textContent = result.message;
    status.classList.toggle('is-error', !result.ok);
    if (result.ok) form.reset();
  } catch {
    status.textContent = 'Your message was not sent. Check your internet and try again, or use WhatsApp.';
    status.classList.add('is-error');
  }

  button.disabled = false;
});
