std = 'luajit'
unused_args = false
globals = { 'script', 'FRR_TEST', 'FRR_CLOCK', 'ac', 'physics', 'ui', 'web', 'vec2', 'rgbm' }
max_line_length = 130
files['tests/'] = { globals = { 'vec2', 'rgbm', 'ac', 'physics', 'ui', 'web', 'script', 'FRR_TEST', 'FRR_CLOCK' } }
files['frr_test.lua'] = { ignore = { '212' } }
