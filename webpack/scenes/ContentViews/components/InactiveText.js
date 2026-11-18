import React from 'react';
import PropTypes from 'prop-types';
import { Content, ContentVariants } from '@patternfly/react-core';

const InactiveText = props => (
  <Content
    ouiaId="inactive-text"
    component={ContentVariants.small}
    style={{
      display: 'inline-flex', alignItems: 'center', margin: 0,
    }}
    {...props}
  >{props.text}
  </Content>
);

InactiveText.propTypes = {
  text: PropTypes.string.isRequired,
};

export default InactiveText;
