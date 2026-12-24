module geo

fn test_random_ipv4() {
	for _ in 0 .. 50 {
		ad := random_ipv4('ad').split('.').map(it.int())
		assert ad[0] == 46 && ad[1] == 172 && ad[2] >= 224 && ad[2] < 256 && ad[3] < 256

		block := random_ipv4('1.2.3.0/24')
		assert block.starts_with('1.2.3.')

		some := random_ipv4('ZZ,1.2.3.4/32')
		assert some == '1.2.3.4'

		two := random_ipv4('5.6.7.8,1.2.3.4')
		assert two in ['5.6.7.8', '1.2.3.4']
	}
	assert random_ipv4('ZZ') == ''
}
