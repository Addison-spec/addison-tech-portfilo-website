# Addison Tech portfolio

The website for Addison Tech, my web development business in Lagos.
Live at https://addisontech.xo.je

## What it is built with

- HTML and CSS, with no framework
- JavaScript for the phone menu, the sample till and the contact form
- PHP for sending contact form messages
- PowerShell for the upload script

## How the contact form works

The form opens WhatsApp with the visitor's message already typed. That is set by
`data-whatsapp` on the form in `site/index.html`.

Without `data-whatsapp`, the form uses email:

1. `site/js/main.js` sends the form to `contact.php` without reloading the page.
2. `contact.php` checks the name, the message, and the email or phone number.
3. It saves the message in `storage/`, which visitors cannot open.
4. It sends the message by email over an encrypted connection.

To stop spam, there is a hidden field that only bots fill in, and a limit of five
messages an hour from one address.

## Run it on your computer

    cd site
    php -S localhost:8000

Then open http://localhost:8000.

To send email, copy `config.example.php` to `config.php` and add your mail details.
`config.php` is never uploaded to GitHub.

## Folders

    site/          the website
    upload.bat     starts the upload
    upload.ps1     sends the site to the server and retries failed files
