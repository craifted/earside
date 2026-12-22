# Third-party data in Earside

The bundled file `Earside/Resources/dictionary.sqlite` is built by `tools/build_dictionary.py`
from the two sources below. They keep their own licenses.

## ECDICT: words, phonetics, Chinese meanings and phrases

<https://github.com/skywind3000/ECDICT>

Changed for Earside: trimmed to words and phrases worth learning, meanings shortened.

> MIT License
>
> Copyright (c) 2025 Linwei
>
> Permission is hereby granted, free of charge, to any person obtaining a copy
> of this software and associated documentation files (the "Software"), to deal
> in the Software without restriction, including without limitation the rights
> to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
> copies of the Software, and to permit persons to whom the Software is
> furnished to do so, subject to the following conditions:
>
> The above copyright notice and this permission notice shall be included in all
> copies or substantial portions of the Software.
>
> THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
> IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
> FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
> AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
> LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
> OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
> SOFTWARE.

## Tatoeba: example sentences and their Chinese translations

<https://tatoeba.org>, by the contributors to Tatoeba, licensed under
[Creative Commons Attribution 2.0 France (CC BY 2.0 FR)](https://creativecommons.org/licenses/by/2.0/fr/).

Changed for Earside: up to three sentences were selected per word or phrase, and Chinese
translations in traditional characters were converted to simplified.

## Color names

The palette's color names and values were looked up in
<https://github.com/nevertoday/zhongguo-traditional-colors>. None of its code or files are included.
